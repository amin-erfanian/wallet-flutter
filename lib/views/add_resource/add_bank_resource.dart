// Port of views/add-resource/add-bank-resource.vue: a full-height sheet to add
// (or, with an existing resource, edit) a bank wallet: bank + name, card and
// account numbers, balance (in the main currency), and bank SMS reading.
//
// The Vue watchers (card number -> bank, bank -> logo/colour, bank -> name)
// run from the setters here, only when the watched value really changed.
// SMS reading needs the Android app (BankSmsHooks, set in app.dart): without it
// the section is hidden and a wallet's SMS settings are saved unchanged.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_icon.dart';
import '../../components/common/base/base_sheet_header.dart';
import '../../components/common/base/base_text_input_new.dart';
import '../../components/common/base/base_toggle.dart';
import '../../components/general/bank_selection.dart';
import '../../composables/use_resource_form.dart';
import '../../modules/event_bus/event_bus.dart';
import '../../plugins/toast/toast.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/bank_logo_utilities.dart';
import '../../utilities/is_premium_user_utilities.dart';
import 'resource_form_parts.dart';

/// Filled in by app.dart on Android (SMS auto-import).
class BankSmsHooks {
  /// smsReaderService.ensurePermissions.
  static Future<bool> Function()? ensurePermissions;

  /// The sms-conversations sheet: completes with the picked conversation
  /// (`{address, normalizedAddress}`), or null.
  static Future<Map<String, dynamic>?> Function(BuildContext context, List<String> existingNumbers)?
      pickConversation;

  /// sms-reader.service normalizePhoneNumber.
  static String Function(Object? number)? normalizePhoneNumber;

  /// idbSetLatestProcessedTimestamp.
  static Future<void> Function()? setLatestProcessedTimestamp;

  /// isTWA() in the Vue app: the native Android app can read SMS.
  static bool get canReadSms => ensurePermissions != null;
}

const int _cardNumberLength = 16;
// Resource icon when the bank is unknown or has no logo
const String _defaultIcon = 'credit-card';

Future<ResourceFormResult?> showAddBankResource(
  BuildContext context, {
  ResourceForm? form,
  Map<String, dynamic>? existingResource,
}) {
  return showResourceFormSheet(
    context,
    (_) => AddBankResource(form: form, existingResource: existingResource),
  );
}

class AddBankResource extends ConsumerStatefulWidget {
  const AddBankResource({super.key, this.form, this.existingResource});

  final ResourceForm? form;

  /// When given, the form edits this resource instead of adding one.
  final Map<String, dynamic>? existingResource;

  @override
  ConsumerState<AddBankResource> createState() => _AddBankResourceState();
}

/// The form's own state that the Vue component kept while mounted; kept on
/// the ResourceForm so the add flow's reopened form still has it.
class _BankFormState {
  _BankFormState(this.defaultColor);

  /// The colour without a logo; an edited wallet that already shows a logo
  /// falls back to the add form's default colour.
  final String defaultColor;
  String suggestedName = '';
  String cardNumberError = '';
  String bankError = '';
  String nameError = '';
  bool isCurrencyInfoVisible = false;
}

final Expando<_BankFormState> _bankFormStates = Expando();

class _AddBankResourceState extends ConsumerState<AddBankResource> {
  late final bool _ownsForm = widget.form == null;
  late final ResourceForm _form = widget.form ??
      ResourceForm.of(ref, 'bank', icon: _defaultIcon, existingResource: widget.existingResource);

  late final _BankFormState _state = _bankFormStates[_form] ??= _BankFormState(
    _form.resource['color'] == bankLogoColor ? 'pale-blue' : '${_form.resource['color']}',
  );

  // Only a wallet whose SMS reading is newly on needs the timestamp reset
  late final bool _wasSmsReadingEnabled = widget.existingResource?['smsReadingEnabled'] == true &&
      ((widget.existingResource?['smsPhoneNumbers'] as List?)?.isNotEmpty ?? false);

  bool get _canReadSms => BankSmsHooks.canReadSms;

  @override
  void initState() {
    super.initState();
    _form.addListener(_rebuild);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _form.removeListener(_rebuild);
    if (_ownsForm) _form.dispose();
    super.dispose();
  }

  // ---- the wallet's bank (resource.bankKey): picked from the list, or set
  // from the card number, whose first 6-7 digits identify it

  Map<String, dynamic>? get _selectedBank => findBankByKey(_form.resource['bankKey']);
  String get _bankLogoIcon => getBankLogoIcon(_selectedBank);
  // The chosen bank's logo, or a card for the few banks without a logo file
  String get _bankBadgeIcon => _bankLogoIcon.isNotEmpty ? _bankLogoIcon : _defaultIcon;

  /// Applies [changes], then runs the watchers whose source changed.
  void _change(Map<String, dynamic> changes) {
    final previousCardBank = findBankByCardNumber(_form.resource['cardNumber']);
    final previousBankKey = _form.resource['bankKey'];
    final previousLogo = _bankLogoIcon;

    final next = {..._form.resource, ...changes};

    // A recognized card sets the bank. If the card stops matching (edited or
    // cleared), drop only a bank the card set, not one the user picked.
    final cardBank = findBankByCardNumber(next['cardNumber']);
    if (cardBank?['key'] != previousCardBank?['key']) {
      if (cardBank != null) {
        next['bankKey'] = cardBank['key'];
      } else if (previousCardBank != null && next['bankKey'] == previousCardBank['key']) {
        next['bankKey'] = null;
      }
    }

    final bank = findBankByKey(next['bankKey']);
    if (bank?['key'] != findBankByKey(previousBankKey)?['key']) {
      // Logos keep their own colors, so they sit on the neutral bank color
      final logo = getBankLogoIcon(bank);
      if (logo != previousLogo) {
        next['icon'] = logo.isNotEmpty ? logo : _defaultIcon;
        next['color'] = logo.isNotEmpty ? bankLogoColor : _state.defaultColor;
      }

      // Name the wallet after its bank, but never overwrite a name the user
      // typed: only an empty name or our own previous suggestion is replaced
      final name = '${next['name'] ?? ''}';
      if (name.isEmpty || name == _state.suggestedName) {
        _state.suggestedName = '${bank?['nameFA'] ?? ''}';
        next['name'] = _state.suggestedName;
        if (_state.suggestedName.isNotEmpty) _state.nameError = '';
      }

      if (bank != null) _state.bankError = '';
    }

    _form.update(next);
  }

  // Digits only (the input strips everything else), grouped by 4
  void _setCardNumber(String digits) {
    final value = digits.length > _cardNumberLength ? digits.substring(0, _cardNumberLength) : digits;
    _state.cardNumberError = '';
    _change({'cardNumber': value.replaceAllMapped(RegExp('(.{4})'), (m) => '${m[1]} ').trim()});
  }

  void _setName(String name) {
    _state.nameError = '';
    _change({'name': name});
  }

  Future<void> _openBankSelection() async {
    final selected = _selectedBank;
    final banks = await showBankSelection(context, selectedBanks: [?selected]);
    if (banks == null) return;
    _change({'bankKey': banks.isEmpty ? null : banks.first['key']});
  }

  void _clearZeroBalance() {
    if (_form.currentBalance == '0') _form.update({'currentBalance': ''});
  }

  bool get _smsReadingEnabled => _form.resource['smsReadingEnabled'] == true;

  // Shown as soon as SMS reading is turned on, before any submit: SMS
  // parsing picks the bank's message format from the wallet's bank
  bool get _isBankError => _state.bankError.isNotEmpty || (_smsReadingEnabled && _selectedBank == null);
  bool get _hasBankRowError => _isBankError || _state.nameError.isNotEmpty;

  bool _validate() {
    // Optional, but a partly typed card number is a mistake
    final cardDigits = '${_form.resource['cardNumber'] ?? ''}'.replaceAll(RegExp(r'\s'), '');
    if (cardDigits.isNotEmpty && cardDigits.length != _cardNumberLength) {
      _state.cardNumberError = 'شماره کارت باید ۱۶ رقم باشد.';
    }
    if (_selectedBank == null) _state.bankError = 'بانک را انتخاب کنید.';
    if (_form.name.trim().isEmpty) _state.nameError = 'نام کیف پول الزامی است.';
    setState(() {});
    return _state.cardNumberError.isEmpty && _state.bankError.isEmpty && _state.nameError.isEmpty;
  }

  // A bank wallet always shows its bank's logo: an edited wallet with a
  // custom icon / color gets it on save, even if the bank didn't change.
  // Banks without a logo file keep the wallet's own icon.
  Map<String, dynamic> _bankAppearance() => _bankLogoIcon.isNotEmpty
      ? {'icon': _bankLogoIcon, 'color': bankLogoColor}
      : {'icon': _form.resource['icon'], 'color': _form.resource['color']};

  Future<void> _saveResource() async {
    if (_form.buttonLoading || !_validate()) return;

    var smsFields = <String, dynamic>{};
    var smsReadingEnabled = false;
    if (_canReadSms) {
      if (_smsReadingEnabled && _form.smsPhoneNumbers.isEmpty) {
        toast.error('لطفاً حداقل یک شماره پیامکی اضافه کنید.');
        return;
      }
      final normalize = BankSmsHooks.normalizePhoneNumber!;
      final sanitizedNumbers = [
        for (final number in _form.smsPhoneNumbers)
          if (normalize(number).isNotEmpty) normalize(number),
      ];
      smsReadingEnabled = _smsReadingEnabled && sanitizedNumbers.isNotEmpty;
      smsFields = {'smsPhoneNumbers': sanitizedNumbers, 'smsReadingEnabled': smsReadingEnabled};
    }

    final balance = _form.currentBalance;
    final payload = <String, dynamic>{
      ..._form.resource,
      ..._bankAppearance(),
      'name': _form.name.trim(),
      'currentBalance': balance.isEmpty ? '0' : balance,
      ...smsFields,
    };

    final navigator = Navigator.of(context);
    await submitResourceWithConfirmation(
      context,
      ref,
      _form,
      payload,
      // Start SMS processing from now, so previously received messages
      // aren't imported into the resource
      afterSave: () async {
        if (smsReadingEnabled && !_wasSmsReadingEnabled) {
          await BankSmsHooks.setLatestProcessedTimestamp?.call();
        }
      },
      onDone: () => navigator.pop(_form.isEditing ? ResourceFormResult.updated : ResourceFormResult.added),
    );
  }

  // ---- SMS

  Future<bool> _ensureSmsCapability() async {
    if (!_canReadSms) return false;
    final granted = await BankSmsHooks.ensurePermissions!();
    if (!granted) {
      toast.error('مجوز دسترسی به پیامک صادر نشد.');
      return false;
    }
    return true;
  }

  Future<bool> _requirePremium() async {
    if (await isPremiumUser()) return true;
    _form.update({'smsReadingEnabled': false});
    eventBus.publish(AppEvents.premiumPurchase, 'sms-reading');
    return false;
  }

  Future<void> _handleSmsToggle(bool shouldEnable) async {
    if (!await _requirePremium()) return;

    if (shouldEnable) {
      if (!await _ensureSmsCapability()) {
        _form.update({'smsReadingEnabled': false});
        return;
      }
      _form.update({'smsReadingEnabled': true});
      if (_form.smsPhoneNumbers.isEmpty) await _pickSmsNumber();
    } else {
      _form.update({'smsReadingEnabled': false, 'smsPhoneNumbers': <String>[]});
    }
  }

  Future<void> _handleAddPhone() async {
    if (!await _requirePremium()) return;
    if (!await _ensureSmsCapability()) return;
    await _pickSmsNumber();
  }

  Future<void> _pickSmsNumber() async {
    final conversation = await BankSmsHooks.pickConversation?.call(context, _form.smsPhoneNumbers);
    // turning SMS reading off closes the picker in Vue; a late pick is ignored
    if (conversation == null || !mounted || !_smsReadingEnabled) return;
    final normalize = BankSmsHooks.normalizePhoneNumber!;
    final normalized = normalize(conversation['normalizedAddress'] ?? conversation['address']);
    if (normalized.isEmpty) {
      toast.error('شماره انتخاب‌شده معتبر نیست.');
      return;
    }
    if (_form.smsPhoneNumbers.any((number) => normalize(number) == normalized)) {
      toast.info('این شماره قبلاً اضافه شده است.');
      return;
    }
    _form.update({'smsPhoneNumbers': [..._form.smsPhoneNumbers, normalized]});
  }

  void _removePhoneNumber(int index) {
    _form.update({'smsPhoneNumbers': [..._form.smsPhoneNumbers]..removeAt(index)});
  }

  // ---- view

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final form = _form;

    return ResourceFormScaffold(
      header: BaseSheetHeader(
        title: form.isEditing ? 'ویرایش کیف پول بانکی' : 'افزودن کیف پول بانکی',
        onBack: () => Navigator.of(context).pop(),
      ),
      fields: [
        _bankRow(p),
        BaseTextInputNew(
          name: 'cardNumber',
          label: 'شماره کارت',
          direction: TextDirection.ltr,
          keyboardType: TextInputType.number,
          placeholder: '1234 1234 1234 1234',
          isNumber: true,
          supportsPersianDigits: true,
          value: '${form.resource['cardNumber'] ?? ''}',
          isError: _state.cardNumberError.isNotEmpty,
          hint: _state.cardNumberError,
          hintIcon: true,
          onChanged: _setCardNumber,
        ),
        BaseTextInputNew(
          name: 'accountNumber',
          label: 'شماره حساب',
          placeholder: '10 1000 10',
          direction: TextDirection.ltr,
          keyboardType: TextInputType.number,
          supportsPersianDigits: true,
          value: '${form.resource['accountNumber'] ?? ''}',
          onChanged: (value) => form.update({'accountNumber': value}),
        ),
        _balanceGroup(p),
        if (_canReadSms) ...[
          // double the body gap above the SMS section
          Padding(padding: EdgeInsets.only(top: space(5)), child: _smsToggle(p)),
          if (_smsReadingEnabled) _senderRows(p),
        ],
      ],
      actions: ResourceFormActions(
        form: form,
        onSave: _saveResource,
        onDeleted: () => Navigator.of(context).pop(ResourceFormResult.deleted),
      ),
    );
  }

  // bank + wallet name share one label
  Widget _bankRow(PoolatoColors p) {
    final labelColor = _hasBankRowError ? p.error : p.onSurfaceVariant;
    final selectedBank = _selectedBank;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'انتخاب بانک'),
              TextSpan(text: ' *', style: TextStyle(color: p.error)),
            ]),
            style: PoolatoTypography.bodySmall.copyWith(color: labelColor),
          ),
        ),
        SizedBox(height: space(1.5)),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            InputSideBox(
              key: const ValueKey('resource-bank'),
              semanticLabel: selectedBank != null ? '${selectedBank['nameFA']}' : 'انتخاب بانک',
              borderColor: _isBankError ? p.error : null,
              onTap: _openBankSelection,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selectedBank != null)
                    BaseIcon(_bankBadgeIcon, key: ValueKey(_bankBadgeIcon), size: 24, color: p['input-icon'])
                  else
                    Text('بانک', style: PoolatoTypography.bodyMedium.copyWith(color: p['input-placeholder'])),
                  const PickerChevron(),
                ],
              ),
            ),
            SizedBox(width: space(2)),
            Expanded(
              child: BaseTextInputNew(
                name: 'resourceName',
                clearable: true,
                placeholder: 'نام کیف پول',
                value: _form.name,
                isError: _state.nameError.isNotEmpty,
                onChanged: _setName,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _info(PoolatoColors p, String text) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: BaseIcon('info-circle', size: 14, color: p.textOnMain40),
          ),
          SizedBox(width: space(1)),
          Expanded(child: Text(text, style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain40))),
        ],
      );

  Widget _balanceGroup(PoolatoColors p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: BaseTextInputNew(
                name: 'balance',
                label: balanceLabel(_form),
                direction: TextDirection.ltr,
                keyboardType: TextInputType.number,
                placeholder: '0',
                disabled: !isBalanceEditable(_form),
                value: _form.currentBalance,
                onChanged: _form.setCurrentBalanceValue,
                onFocus: _clearZeroBalance,
              ),
            ),
            SizedBox(width: space(2)),
            // Bank wallets use the currency from settings (rial/toman)
            InputSideBox(
              key: const ValueKey('resource-currency'),
              padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(4)),
              borderColor: const Color(0x00000000),
              backgroundColor: p['badge-background'],
              onTap: () => setState(() => _state.isCurrencyInfoVisible = !_state.isCurrencyInfoVisible),
              child: Text(
                _form.shownCurrency,
                style: PoolatoTypography.bodyMedium.copyWith(fontSize: 12, color: p.onSurfaceVariant),
              ),
            ),
          ],
        ),
        if (_state.isCurrencyInfoVisible) ...[
          SizedBox(height: space(1.5)),
          _info(
            p,
            'کیف پول بانکی، تنها می‌تواند ریالی یا تومانی باشد. واحد پولی اصلی از '
            'تنظیمات قابل تغییر است.',
          ),
        ],
      ],
    );
  }

  Widget _smsToggle(PoolatoColors p) {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => _handleSmsToggle(!_smsReadingEnabled),
            child: Text(
              'خواندن خودکار پیامک بانکی',
              style: PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain10),
            ),
          ),
        ),
        SizedBox(width: space(4)),
        BaseToggle(
          key: const ValueKey('sms-reading-switch'),
          checked: _smsReadingEnabled,
          onChanged: _handleSmsToggle,
        ),
      ],
    );
  }

  // one row per sender; with none yet, a single empty row opens the picker.
  // Add sits only on the last row, next to the input.
  Widget _senderRows(PoolatoColors p) {
    final numbers = _form.smsPhoneNumbers;
    final senderRows = numbers.isNotEmpty ? numbers : [''];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < senderRows.length; index++) ...[
          if (index > 0) SizedBox(height: space(1.5)),
          Row(
            key: ValueKey(senderRows[index].isEmpty ? 'empty' : senderRows[index]),
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: senderRows[index].isEmpty ? _handleAddPhone : null,
                  child: AbsorbPointer(
                    child: BaseTextInputNew(
                      name: 'smsSender$index',
                      label: index == 0 ? 'سرشماره' : '',
                      direction: TextDirection.ltr,
                      placeholder: 'انتخاب سرشماره',
                      value: senderRows[index],
                      onChanged: (_) {},
                    ),
                  ),
                ),
              ),
              if (index == senderRows.length - 1) ...[
                SizedBox(width: space(2)),
                InputSideBox(
                  semanticLabel: 'افزودن سرشماره',
                  onTap: _handleAddPhone,
                  child: BaseIcon('add', size: 20, color: p.textOnMain20),
                ),
              ],
              if (senderRows[index].isNotEmpty) ...[
                SizedBox(width: space(2)),
                InputSideBox(
                  semanticLabel: 'حذف سرشماره',
                  borderColor: p.error,
                  onTap: () => _removePhoneNumber(index),
                  child: BaseIcon('trash-bin', size: 20, color: p.error),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}
