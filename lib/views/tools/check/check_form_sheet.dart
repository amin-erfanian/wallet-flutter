// Port of views/tools/check/check-form-sheet.vue: adds a check or, with
// [existingCheck], edits it: paid or received, the amount (tinted by the
// type), the bank, the serial number, the due date, its reminders, the
// status, the counterparties and a note. Editing also offers deleting it.
//
// A check keeps the currency it was saved in; a toman one is typed in rial
// when rial is the main currency, and back.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_sheet_header.dart';
import '../../../components/common/base/base_tab_switcher.dart';
import '../../../components/common/base/base_text_input_new.dart';
import '../../../components/general/bank_selection.dart';
import '../../../components/general/confirmation_modal.dart';
import '../../../components/general/contact_selection.dart';
import '../../../components/general/date_picker.dart';
import '../../../components/general/loading_circle_tick.dart';
import '../../../components/shared/form_fields.dart';
import '../../../components/view_component/reminder/reminders_field.dart';
import '../../../composables/use_main_currency.dart';
import '../../../constants/check.dart';
import '../../../stores/check/check_notifier.dart';
import '../../../stores/reminder/reminder_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/bank_logo_utilities.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/jalaali_calculations.dart';
import '../../../utilities/js_values.dart';
import '../../../utilities/persian_to_english_digits_utilities.dart';
import '../../../utilities/reminder_utilities.dart';
import '../notes/note_form_sheet.dart' show formRemindersOf;
import 'check_card.dart' show checkBankOf;
import 'check_status_sheet.dart';

enum CheckFormResult { saved, deleted }

Future<CheckFormResult?> showCheckFormSheet(BuildContext context, {Rec? existingCheck}) =>
    showPoolatoSheet<CheckFormResult>(
      context,
      size: const SheetSize.full(),
      isRounded: false,
      hasHandle: false,
      swipeToDismiss: false,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => CheckFormSheet(existingCheck: existingCheck),
    );

/// Asks, then runs [onConfirm] (its errors are its own).
Future<bool> confirmCheckDelete(BuildContext context, {Future<void> Function()? onConfirm}) => showConfirmationModal(
      context,
      variant: ConfirmationVariant.danger,
      title: 'آیا نسبت به حذف چک اطمینان دارین؟',
      hint: 'در صورت تایید، چک و یادآورهای آن برای همیشه حذف خواهند شد.',
      confirmText: 'حذف کن!',
      cancelText: 'نه! بیخیال',
      onConfirm: onConfirm,
    );

const List<TabItem> _typeTabs = [
  (key: 'expense', label: 'پرداختی'),
  (key: 'income', label: 'دریافتی'),
];

class CheckFormSheet extends ConsumerStatefulWidget {
  const CheckFormSheet({super.key, this.existingCheck});

  /// When given, the sheet edits this check instead of adding one
  final Rec? existingCheck;

  @override
  ConsumerState<CheckFormSheet> createState() => _CheckFormSheetState();
}

class _CheckFormSheetState extends ConsumerState<CheckFormSheet> {
  Rec? get _existing => widget.existingCheck;
  bool get _isEditing => _existing != null;

  MainCurrency get _main => ref.read(mainCurrencyProvider);

  // a new check has no currency yet: it's saved in the main one
  Object? get _storedCurrency =>
      jsTruthy(_check['currency']) ? _check['currency'] : _main.mainCurrency?['name'];

  Object? get _shownCurrency => _main.mainUnitOf(_storedCurrency);

  num _roundAmount(num amount) => jsNum(jsRound(amount * 100) / 100);

  String _toShownAmount(Object? amount, Object? currency) =>
      jsTruthy(removeCommas(amount)) ? jsNumberToString(_roundAmount(_main.mainUnitAmount(removeCommas(amount), currency))) : '';

  Object? _toStoredAmount(Object? amount) {
    // left as it was: no rounding on the way back
    if (_isEditing && amount == _toShownAmount(_existing!['amount'], _existing!['currency'])) {
      return _existing!['amount'];
    }
    if (_shownCurrency == _storedCurrency) return amount;
    return _roundAmount(_main.convertToCurrency(jsNumber(amount), _shownCurrency, _storedCurrency));
  }

  late Rec _check = _isEditing
      ? {
          ..._existing!,
          'amount': _toShownAmount(_existing!['amount'], _existing!['currency']),
          'contacts': [...(_existing!['contacts'] as List? ?? const [])],
        }
      : {
          'type': 'expense',
          'amount': '',
          'bank': null,
          'status': 'in_progress',
          'idNumber': '',
          'due': getCurrentJalaaliDateTime(),
          'contacts': <dynamic>[],
          'description': '',
        };

  // the check's reminders as the form shows them; saved with the check
  late List<Rec> _reminders = _isEditing ? formRemindersOf(ref, 'check', _existing!['id']) : [];

  late final TextEditingController _amount =
      TextEditingController(text: formatNumberWithCommas(_check['amount']));
  late final TextEditingController _description =
      TextEditingController(text: '${_check['description'] ?? ''}');

  bool _isSaving = false;
  bool _isSaveComplete = false;
  bool _isDeleting = false;
  bool _isDeleteComplete = false;

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  void _set(String key, Object? value) {
    if (mounted) setState(() => _check = {..._check, key: value});
  }

  List<Rec> get _contacts =>
      [for (final c in _check['contacts'] as List) Map<String, dynamic>.from(c as Map)];

  // digits only, Persian ones too; no leading zero, up to 12 digits
  void _setAmount(String raw) {
    // a converted amount can have a fraction: editing it drops that
    final value = persianToEnglishDigits(removeCommas(raw) ?? '').split('.').first;
    if (RegExp(r'^(?!0)[0-9]*$').hasMatch(value) && value.length <= 12) _set('amount', value);
    // shows the kept value when the typed one was refused
    final text = formatNumberWithCommas(_check['amount']);
    if (_amount.text != text) {
      _amount.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
    }
  }

  void _setIdNumber(String raw) {
    final digits = persianToEnglishDigits(raw).replaceAll(RegExp(r'\D'), '');
    _set('idNumber', digits.length > 16 ? digits.substring(0, 16) : digits);
  }

  Future<void> _openDatePicker() async {
    final picked = await showPoolatoSheet<String>(
      context,
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (sheetContext) => DatePicker(
        title: 'تاریخ سررسید',
        value: '${_check['due']}',
        onChanged: (value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (picked != null) _set('due', picked);
  }

  Future<void> _openBankSelection() async {
    final banks = await showBankSelection(context);
    if (banks == null || banks.isEmpty) return;
    final bank = banks.first;
    _set('bank', {'icon': bank['icon'], 'nameFA': bank['nameFA'], 'key': bank['key']});
  }

  Future<void> _openContactSelection() async {
    final contacts = await showContactSelection(context, selectedContacts: _contacts, showAddContact: true);
    if (contacts != null) _set('contacts', [...contacts]);
  }

  // saving a check that leaves deposited / collected deletes its related
  // transaction (the store does it), so that's asked first
  Future<void> _openStatusSelection() async {
    final status = await showCheckStatusSheet(context, selected: _check['status']);
    if (status == null || !mounted) return;
    final isLeavingTransaction = jsTruthy(_existing?['transactionId']) &&
        CHECK_TRANSACTION_STATUSES.contains(_existing!['status']) &&
        !CHECK_TRANSACTION_STATUSES.contains(status);
    if (isLeavingTransaction && status != _check['status']) {
      await confirmCheckStatusChange(
        context,
        hint: 'با ذخیره، تراکنش ثبت شده‌ی این چک حذف و مبلغش به حساب برمی‌گردد.',
        onConfirm: () async => _set('status', status),
      );
      return;
    }
    _set('status', status);
  }

  // the fields the store's schema requires
  bool get _canSave =>
      jsTruthy(_check['amount']) &&
      jsTruthy(_check['bank']) &&
      jsTruthy(_check['idNumber']) &&
      jsTruthy(_check['status']) &&
      jsTruthy(_check['due']);

  Future<void> _saveCheck() async {
    if (!_canSave || _isSaving) return;
    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    final store = ref.read(checkProvider.notifier);
    final reminderStore = ref.read(reminderProvider.notifier);
    try {
      final toSave = <String, dynamic>{
        ..._check,
        'description': _description.text,
        'amount': _toStoredAmount(_check['amount']),
        'currency': _storedCurrency,
      };
      var checkId = toSave['id'];
      if (_isEditing) {
        await store.editCheck(toSave);
      } else {
        // a new check's id is made when it's added
        checkId = (await store.createCheck(toSave))['id'];
      }
      await reminderStore.setTargetReminders({'type': 'check', 'id': checkId}, _reminders);
      if (!mounted) return;
      setState(() => _isSaveComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop(CheckFormResult.saved);
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _isSaveComplete = false;
        });
      }
    }
  }

  Future<void> _deleteCheck() async {
    if (_isDeleting) return;
    if (!await confirmCheckDelete(context) || !mounted) return;
    setState(() => _isDeleting = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(checkProvider.notifier).deleteCheck(_check);
      if (!mounted) return;
      setState(() => _isDeleteComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) navigator.pop(CheckFormResult.deleted);
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _isDeleting = false;
          _isDeleteComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    ref.watch(mainCurrencyProvider);
    final bank = checkBankOf(_check);
    final logo = getBankLogoIcon(bank);
    final contactNames = _contacts.map((c) => c['name']).join('، ');

    return Container(
      color: p.surfaceContainer,
      padding: EdgeInsets.only(bottom: sheetKeyboardInset(context)),
      child: Column(
        children: [
          BaseSheetHeader(
            title: _isEditing ? 'ویرایش چک' : 'افزودن چک',
            backgroundColor: p.surfaceContainer,
            onBack: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(space(4), space(2), space(4), space(4)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: space(4),
                children: [
                  BaseTabSwitcher(tabs: _typeTabs, value: '${_check['type']}', onChanged: (v) => _set('type', v)),
                  _amountBox(p),
                  LabeledField(
                    label: 'بانک',
                    required: true,
                    child: FormSelectBox(
                      key: const ValueKey('check-bank'),
                      text: jsTruthy(bank?['nameFA']) ? '${bank!['nameFA']}' : 'انتخاب بانک',
                      isEmpty: bank == null,
                      // same neutral backdrop bank logos get in the bank list
                      leading: bank == null
                          ? null
                          : Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(shape: BoxShape.circle, color: p['bank-icon-background']),
                              child: logo.isEmpty ? null : BaseIcon(logo, size: 20),
                            ),
                      onTap: _openBankSelection,
                    ),
                  ),
                  BaseTextInputNew(
                    key: const ValueKey('check-id-number'),
                    name: 'checkIdNumber',
                    label: 'شماره چک',
                    required: true,
                    direction: TextDirection.ltr,
                    keyboardType: TextInputType.number,
                    supportsPersianDigits: true,
                    maxLength: 16,
                    value: '${_check['idNumber'] ?? ''}',
                    onChanged: _setIdNumber,
                  ),
                  LabeledField(
                    label: 'تاریخ سررسید',
                    required: true,
                    child: FormDateBox(
                      name: 'check',
                      date: '${_check['due']}',
                      onOpen: _openDatePicker,
                      onChanged: (date) => _set('due', date),
                    ),
                  ),
                  RemindersField(
                    reminders: _reminders,
                    onChanged: (list) => setState(() => _reminders = list),
                    subtitle: getCheckReminderSubtitle({..._check, 'currency': _shownCurrency}),
                    dueDate: '${_check['due']}',
                  ),
                  LabeledField(
                    label: 'وضعیت چک',
                    required: true,
                    child: FormSelectBox(
                      key: const ValueKey('check-status'),
                      text: CHECK_STATUS_MAPPER[_check['status']] ?? '',
                      onTap: _openStatusSelection,
                    ),
                  ),
                  LabeledField(
                    label: 'طرف حساب',
                    child: FormSelectBox(
                      key: const ValueKey('check-contacts'),
                      text: contactNames.isEmpty ? 'انتخاب کنید' : contactNames,
                      isEmpty: contactNames.isEmpty,
                      onTap: _openContactSelection,
                    ),
                  ),
                  LabeledField(
                    label: 'یادداشت',
                    child: FormTextArea(
                      key: const ValueKey('check-description'),
                      controller: _description,
                      placeholder: 'مثلا بابت اجاره مغازه',
                      rows: 2,
                      minHeight: 72,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: space(3.5), horizontal: space(4)),
            child: Row(
              children: [
                Expanded(
                  child: BaseButton(
                    key: const ValueKey('check-submit'),
                    isBlock: true,
                    isLoading: _isSaving,
                    disabled: !_canSave,
                    loading: LoadingCircleTick(isLoadingComplete: _isSaveComplete),
                    prependIcon: _isEditing ? null : 'add',
                    onPressed: _saveCheck,
                    child: Text(_isEditing ? 'ذخیره تغییرات' : 'افزودن چک'),
                  ),
                ),
                if (_isEditing) ...[
                  SizedBox(width: space(3)),
                  FormDeleteButton(
                    key: const ValueKey('check-delete'),
                    label: 'حذف چک',
                    color: p['muted-button-background'],
                    onTap: _deleteCheck,
                    isDeleting: _isDeleting,
                    isComplete: _isDeleteComplete,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // tinted by the check's type, like the add transaction page
  Widget _amountBox(PoolatoColors p) {
    final amountStyle = TextStyle(
        fontFamily: kFontFamily, fontSize: 20, height: 28 / 20, fontWeight: FontWeight.w700, color: p.onSurface);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.ease,
      padding: EdgeInsets.symmetric(vertical: space(3.5), horizontal: space(4)),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.r3x),
        color: _check['type'] == 'income' ? p.success.withValues(alpha: 0.2) : p.error.withValues(alpha: 0.18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('مبلغ', style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
                SizedBox(height: space(1)),
                TextField(
                  key: const ValueKey('check-amount'),
                  controller: _amount,
                  onChanged: _setAmount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.right,
                  style: amountStyle,
                  decoration: InputDecoration.collapsed(
                    hintText: '0',
                    hintStyle: amountStyle.copyWith(color: p['input-placeholder']),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: space(3)),
          Container(
            constraints: const BoxConstraints(minWidth: 68),
            height: 32,
            padding: EdgeInsets.symmetric(horizontal: space(2)),
            decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r2x)),
            child: Center(
              widthFactor: 1,
              child: Text(
                '${_shownCurrency ?? ''}',
                style: PoolatoTypography.bodySmall.copyWith(fontWeight: FontWeight.w500, color: p.onSurface),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
