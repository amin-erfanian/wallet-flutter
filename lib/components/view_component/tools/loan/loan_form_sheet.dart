// Port of components/view-component/tools/loan/loan-form-sheet.vue: a full
// page that adds a loan or, with [existingLoan], edits it. Its look (icon
// and colour), title, installment amount and currency (toman and rial typed
// in the main one of the two, saved in the loan's own), the first due date
// (with a day back / forward), an optional bank, the counts (all, and paid
// so far), the repeat (every N days / weeks / months / years), a summary,
// its reminders and a note. Editing also offers deleting it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../constants/loan.dart';
import '../../../../stores/loan/loan_notifier.dart';
import '../../../../stores/reminder/reminder_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/bank_logo_utilities.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/get_formatted_date.dart';
import '../../../../utilities/jalaali_calculations.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/loan_installments_utilities.dart';
import '../../../../utilities/loan_schedule_utilities.dart';
import '../../../../utilities/persian_to_english_digits_utilities.dart';
import '../../../../utilities/reminder_utilities.dart';
import '../../../../utilities/transaction_currency_utilities.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';
import '../../../common/base/base_icon.dart';
import '../../../common/base/base_sheet_header.dart';
import '../../../common/base/base_tab_switcher.dart';
import '../../../common/base/base_text_input_new.dart';
import '../../../general/bank_selection.dart';
import '../../../general/confirmation_modal.dart';
import '../../../general/date_picker.dart';
import '../../../general/loading_circle_tick.dart';
import '../../../shared/currencies_bottom_sheet_component.dart';
import '../../../shared/icon_palette_bottom_sheet_component.dart';
import '../../reminder/reminders_field.dart';
import 'repeat_unit_bottom_sheet.dart';

/// What the form closed with (loan:added / loan:update / loan:delete).
enum LoanFormResult { added, updated, deleted }

Future<LoanFormResult?> showLoanFormSheet(BuildContext context, {Map<String, dynamic>? existingLoan}) =>
    showPoolatoSheet<LoanFormResult>(
      context,
      size: const SheetSize.full(),
      isRounded: false,
      hasHandle: false,
      swipeToDismiss: false,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => LoanFormSheet(existingLoan: existingLoan),
    );

const Map<String, String> _directionLabels = {
  'payable': 'پرداختی (وام گرفتم)',
  'receivable': 'دریافتی (قرض دادم)',
};

final List<TabItem> _directionTabs = [
  for (final key in LOAN_DIRECTIONS) (key: key, label: _directionLabels[key] ?? key),
];

const int _maxCount = 1000;
// repeat every 1–99 units
const int _maxEvery = 99;
int _clampEvery(int value) => value.clamp(1, _maxEvery);

class LoanFormSheet extends ConsumerStatefulWidget {
  const LoanFormSheet({super.key, this.existingLoan});

  /// When given, the sheet edits this loan instead of adding one
  final Map<String, dynamic>? existingLoan;

  @override
  ConsumerState<LoanFormSheet> createState() => _LoanFormSheetState();
}

class _LoanFormSheetState extends ConsumerState<LoanFormSheet> {
  bool get _isEditing => widget.existingLoan != null;

  MainCurrency get _main => ref.read(mainCurrencyProvider);

  num _roundAmount(Object? value) {
    final n = value is num ? value : jsNumber(value);
    return jsNum(jsRound((n.isNaN ? 0 : n) * 100) / 100);
  }

  // a loan in the other one of toman and rial is shown and typed in the main
  // one, and saved back in its own (its installments are in it)
  String _toShownAmount(Object? amount, Object? currency) {
    final n = jsNumber(removeCommas('${amount ?? ''}'));
    return formatNumberWithCommas(jsNumberToString(_roundAmount(_main.toMainUnit(n.isNaN ? 0 : n, currency).amount)));
  }

  Object? _toStoredAmount(Object? amount, Object? currency) {
    final shown = _main.mainUnitOf(currency);
    if (!jsTruthy(amount) || !jsTruthy(shown) || shown == currency) return amount;
    final n = jsNumber(removeCommas('$amount'));
    return formatNumberWithCommas(jsNumberToString(_roundAmount(_main.convertToCurrency(n.isNaN ? 0 : n, shown, currency))));
  }

  // The form's fields. Counts are strings while typed; paidCount becomes
  // paidPayments on save.
  Map<String, dynamic> _createLoan() => {
        'direction': DEFAULT_LOAN_DIRECTION,
        'title': '',
        'icon': 'cash',
        'color': 'peacock',
        'amount': '',
        'currency': jsTruthy(_main.mainCurrency?['name']) ? _main.mainCurrency!['name'] : 'تومان',
        'firstPayDate': getCurrentJalaaliDateTime(),
        'counterparty': null,
        'totalPaymentsCount': '',
        'paidCount': '',
        'paymentPeriod': {
          'every': 1,
          'period': {...DEFAULT_PAYMENT_PERIOD},
        },
        'description': '',
      };

  // the edit form starts from the loan as it is saved; loans saved before
  // these fields existed get their defaults
  Map<String, dynamic> _fromExistingLoan(Map<String, dynamic> existing) {
    final paymentPeriod = existing['paymentPeriod'] as Map?;
    return {
      'direction': jsTruthy(existing['direction']) ? existing['direction'] : DEFAULT_LOAN_DIRECTION,
      'title': existing['title'],
      'icon': existing['icon'],
      'color': existing['color'],
      'amount': jsTruthy(existing['amount']) ? _toShownAmount(existing['amount'], existing['currency']) : '',
      'currency': existing['currency'],
      'firstPayDate': existing['firstPayDate'],
      'counterparty': existing['counterparty'] is Map ? {...existing['counterparty'] as Map} : null,
      'totalPaymentsCount': '${existing['totalPaymentsCount'] ?? ''}',
      'paidCount': '${(existing['paidPayments'] as List?)?.length ?? 0}',
      'paymentPeriod': {
        'every': jsTruthy(paymentPeriod?['every']) ? paymentPeriod!['every'] : 1,
        'period': {...(paymentPeriod?['period'] as Map? ?? DEFAULT_PAYMENT_PERIOD)},
      },
      'description': existing['description'] ?? '',
    };
  }

  late Map<String, dynamic> _loan = _isEditing ? _fromExistingLoan(widget.existingLoan!) : _createLoan();

  // the loan's reminders as the form shows them; saved with the loan
  late List<Map<String, dynamic>> _reminders = _isEditing
      ? [
          for (final r in ref.read(reminderProvider).remindersOf('loan', widget.existingLoan!['id']))
            {'id': r['id'], 'offsetDays': r['offsetDays'], 'time': r['time']},
        ]
      : [];

  bool _isSaving = false;
  bool _isSaveComplete = false;
  bool _isDeleting = false;
  bool _isDeleteComplete = false;

  late final TextEditingController _everyController =
      TextEditingController(text: '${(_loan['paymentPeriod'] as Map)['every']}');
  late final TextEditingController _descriptionController =
      TextEditingController(text: '${_loan['description'] ?? ''}');
  final FocusNode _everyFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    // blur puts back a valid number
    _everyFocus.addListener(() {
      if (!_everyFocus.hasFocus) _normalizeEvery();
    });
  }

  @override
  void dispose() {
    _everyController.dispose();
    _descriptionController.dispose();
    _everyFocus.dispose();
    super.dispose();
  }

  void _set(String key, Object? value) => setState(() => _loan = {..._loan, key: value});

  Map<String, dynamic> get _paymentPeriod => Map<String, dynamic>.from(_loan['paymentPeriod'] as Map);

  void _setPaymentPeriod(Map<String, dynamic> changes) => _set('paymentPeriod', {..._paymentPeriod, ...changes});

  String get _shownCurrency {
    final shown = _main.mainUnitOf(_loan['currency']);
    return jsTruthy(shown) ? '$shown' : '${_loan['currency'] ?? ''}';
  }

  // a rejected value is put back by the input, which shows the model
  void _setAmount(String raw) {
    final value = persianToEnglishDigits(removeCommas(raw) ?? '');
    if (!RegExp(r'^(?!0)[0-9]*$').hasMatch(value) || value.length > 15) {
      setState(() {});
      return;
    }
    _set('amount', formatNumberWithCommas(value));
  }

  void _setCount(String field, String value) {
    if (value.isNotEmpty && jsNumber(value) > _maxCount) {
      setState(() {});
      return;
    }
    _set(field, value.replaceFirst(RegExp(r'^0+(?=\d)'), ''));
  }

  int get _every {
    final n = jsNumber(_paymentPeriod['every']);
    return n.isNaN || n == 0 ? 1 : n.toInt();
  }

  void _stepEvery(int delta) {
    final next = _clampEvery(_every + delta);
    _everyController.text = '$next';
    _setPaymentPeriod({'every': next});
  }

  // typing may leave it empty for a moment; blur puts back a valid number
  void _setEvery(String raw) {
    final digits = persianToEnglishDigits(raw).replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) {
      _setPaymentPeriod({'every': ''});
      return;
    }
    final every = _clampEvery(int.parse(digits));
    _everyController.value = TextEditingValue(text: '$every', selection: TextSelection.collapsed(offset: '$every'.length));
    _setPaymentPeriod({'every': every});
  }

  void _normalizeEvery() {
    final every = _clampEvery(_every);
    _everyController.text = '$every';
    _setPaymentPeriod({'every': every});
  }

  void _shiftDate(int days) {
    final p = '${_loan['firstPayDate']}'.split('/').map((s) => int.tryParse(s) ?? 0).toList();
    final next = addDaysToJalaali((jy: p[0], jm: p[1], jd: p[2]), days);
    _set('firstPayDate', '${next.jy}/${next.jm}/${next.jd}');
  }

  Future<void> _openDatePicker() async {
    final p = context.palette;
    final picked = await showPoolatoSheet<String>(
      context,
      mutedHandle: true,
      backgroundColor: p.surfaceContainer,
      builder: (sheetContext) => DatePicker(
        title: 'موعد اولین قسط',
        value: '${_loan['firstPayDate']}',
        onChanged: (value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (picked != null) _set('firstPayDate', picked);
  }

  Future<void> _openAppearance() => showIconPaletteBottomSheet(
        context,
        title: 'شخصی سازی ظاهر تسهیلات',
        selectedIcon: '${_loan['icon']}',
        selectedColor: '${_loan['color']}',
        onIcon: (icon) => _set('icon', icon),
        onColor: (color) => _set('color', color),
      );

  // the shown one of toman and rial keeps the loan's own unit
  Future<void> _openCurrency() async {
    final currency = await showCurrenciesBottomSheet(context);
    if (currency == null) return;
    final isSameMoney = isRialOrToman(currency['name']) && isRialOrToman(_loan['currency']);
    if (!isSameMoney) _set('currency', currency['name']);
  }

  Future<void> _openBankSelection() async {
    final banks = await showBankSelection(context);
    if (banks == null || banks.isEmpty) return;
    final bank = banks.first;
    _set('counterparty', {'type': 'bank', 'key': bank['key'], 'name': bank['nameFA']});
  }

  Map<String, dynamic>? get _selectedBank {
    final counterparty = _loan['counterparty'];
    return counterparty is Map && counterparty['type'] == 'bank' ? findBankByKey(counterparty['key']) : null;
  }

  Future<void> _openRepeatUnit() async {
    final period = await showRepeatUnitBottomSheet(
      context,
      selected: '${(_paymentPeriod['period'] as Map?)?['value'] ?? 'month'}',
      every: _paymentPeriod['every'],
      firstPayDate: '${_loan['firstPayDate'] ?? ''}',
    );
    if (period != null) _setPaymentPeriod({'period': period});
  }

  int get _count {
    final n = jsNumber(_loan['totalPaymentsCount']);
    return n.isNaN ? 0 : n.toInt();
  }

  int get _paidCount {
    final n = jsNumber(_loan['paidCount']);
    return n.isNaN ? 0 : n.toInt();
  }

  bool get _isPaidCountTooHigh => _count > 0 && _paidCount > _count;

  // "36 قسط × 5,800,000 = 208,800,000 تومان" and the schedule under it
  ({String total, String schedule, String paid, String remaining})? get _summary {
    final amountNumber = jsNumber(removeCommas(_loan['amount']));
    final amount = amountNumber.isNaN ? 0 : jsNum(amountNumber);
    if (_count == 0 || amount == 0) return null;

    final currency = _shownCurrency;
    final every = _every;
    final period = _paymentPeriod['period'] as Map? ?? const {};
    final unit = period['value'];
    String money(num value) => formatNumberWithCommas(jsNumberToString(jsNum(value)));

    // "دوشنبه 10 آذر 1404" → ['دوشنبه', '10', 'آذر', '1404']
    final parts = formatJalaaliFullDate('${_loan['firstPayDate']}').split(' ');
    String at(int i) => i < parts.length ? parts[i] : 'undefined';
    final anchor = switch (unit) {
      'day' => '',
      'week' => '، ${at(0)}',
      'month' => '، روز ${at(1)}',
      'year' => '، ${at(1)} ${at(2)}',
      _ => 'undefined',
    };

    final lastDate = formatJalaaliFullDate(
      getLastInstallmentDate({..._loan, 'totalPaymentsCount': _count}),
      showDayName: false,
    );

    final paid = _paidCount < _count ? _paidCount : _count;
    final remainingCount = _count - paid;

    return (
      total: '$_count قسط × ${money(amount)} = ${money(_count * amount)} $currency',
      schedule: 'هر $every ${period['name']}$anchor · آخرین قسط $lastDate',
      paid: paid > 0 ? '$paid قسط پرداخت‌شده' : '',
      remaining: 'مانده: $remainingCount قسط، ${money(remainingCount * amount)} $currency',
    );
  }

  bool get _canSave {
    final amount = jsNumber(removeCommas(_loan['amount']));
    return '${_loan['title'] ?? ''}'.trim().isNotEmpty &&
        amount > 0 &&
        _count > 0 &&
        !_isPaidCountTooHigh &&
        jsTruthy(_loan['currency']) &&
        jsTruthy(_loan['firstPayDate']);
  }

  // paid installments are numbers 1..n. A new loan's "paid so far" count
  // marks the first n; an edit keeps the saved numbers unless the count was
  // changed, and drops any past the new total.
  List<Object?> _buildPaidPayments() {
    final firstN = [for (var i = 0; i < _paidCount; i++) i + 1];
    if (!_isEditing) return firstN;
    final saved = [for (final n in (widget.existingLoan!['paidPayments'] as List? ?? const [])) n];
    final paid = saved.length == _paidCount ? saved : firstN;
    return [for (final n in paid) if (n is num && n <= _count) n];
  }

  Map<String, dynamic> _buildPayload() {
    final fields = {..._loan}..remove('paidCount');
    final paidPayments = _buildPaidPayments();
    return {
      // an edit keeps the fields this form doesn't show (id, installments…)
      ...?widget.existingLoan,
      ...fields,
      'amount': _toStoredAmount(fields['amount'], fields['currency']),
      'title': '${fields['title'] ?? ''}'.trim(),
      'description': '${fields['description'] ?? ''}'.trim(),
      'totalPaymentsCount': _count,
      'paymentPeriod': {
        'every': _every,
        'period': {...(_paymentPeriod['period'] as Map? ?? DEFAULT_PAYMENT_PERIOD)},
      },
      'counterparty': fields['counterparty'] is Map ? {...fields['counterparty'] as Map} : null,
      'paidPayments': paidPayments,
      // an entry per paid number; numbers no longer paid lose their paid date
      'installments': normalizeInstallments({
        'installments': widget.existingLoan?['installments'],
        'paidPayments': paidPayments,
      }),
    };
  }

  Future<void> _saveLoan() async {
    if (!_canSave || _isSaving) return;
    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    try {
      final payload = _buildPayload();
      var loanId = payload['id'];
      final store = ref.read(loanProvider.notifier);
      if (_isEditing) {
        await store.editLoan(payload);
      } else {
        // a new loan's id is made when it's added
        loanId = (await store.addLoan(payload))['id'];
      }
      await ref.read(reminderProvider.notifier).setTargetReminders({'type': 'loan', 'id': loanId}, _reminders);
      if (mounted) setState(() => _isSaveComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop(_isEditing ? LoanFormResult.updated : LoanFormResult.added);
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

  Future<void> _confirmDelete() async {
    final confirmed = await showConfirmationModal(
      context,
      variant: ConfirmationVariant.danger,
      title: 'آیا نسبت به حذف تسهیلات اطمینان دارین؟',
      hint: ' در صورت تایید تسهیلات برای همیشه حذف خواهد شد، درحالی که تراکنش‌های آن باقی خواهند ماند.',
      confirmText: 'حذف کن!',
      cancelText: 'نه! بیخیال',
    );
    if (confirmed && mounted) await _deleteLoan();
  }

  Future<void> _deleteLoan() async {
    setState(() => _isDeleting = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(loanProvider.notifier).deleteLoan(widget.existingLoan!);
      if (mounted) setState(() => _isDeleteComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop(LoanFormResult.deleted);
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
    final label = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);
    final inputText = PoolatoTypography.bodyMedium.copyWith(color: p['input-text']);
    final loanColor = p.iconOrPrimary(_loan['color']);
    final bank = _selectedBank;
    final summary = _summary;

    Widget fieldLabel(String text, {bool required = false}) => Text.rich(
          TextSpan(children: [
            TextSpan(text: text),
            if (required) TextSpan(text: ' *', style: TextStyle(color: p.error)),
          ]),
          style: label,
        );

    Widget field(Widget labelWidget, Widget child) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [labelWidget, SizedBox(height: space(1.5)), child],
        );

    BoxDecoration box() => BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.r3x),
          border: Border.all(color: p['surface-outline-variant']),
        );

    Widget chevronDown() =>
        RotatedBox(quarterTurns: 3, child: BaseIcon('arrow-left', size: 18, color: p['input-icon']));

    Widget smallButton(String key, String label, Widget child, VoidCallback onTap) => Semantics(
          button: true,
          label: label,
          child: GestureDetector(
            key: ValueKey(key),
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(width: 32, height: 32, child: Center(child: child)),
          ),
        );

    return ColoredBox(
      color: p.surfaceContainer,
      child: Column(
        children: [
          BaseSheetHeader(
            title: _isEditing ? 'ویرایش تسهیلات' : 'افزودن تسهیلات',
            backgroundColor: p.surfaceContainer,
            onBack: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(space(4), space(2), space(4), space(8)),
              children: [
                // shown once a second direction (receivable) is offered
                if (_directionTabs.length > 1) ...[
                  BaseTabSwitcher(
                    tabs: _directionTabs,
                    value: '${_loan['direction']}',
                    onChanged: (v) => _set('direction', v),
                  ),
                  SizedBox(height: space(6)),
                ],
                Column(
                  children: [
                    Semantics(
                      button: true,
                      label: 'تغییر آیکون و رنگ',
                      child: GestureDetector(
                        key: const ValueKey('loan-appearance'),
                        onTap: _openAppearance,
                        child: SizedBox(
                          width: 72,
                          height: 72,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                width: 72,
                                height: 72,
                                alignment: Alignment.center,
                                decoration:
                                    BoxDecoration(shape: BoxShape.circle, color: loanColor.withValues(alpha: 0.1)),
                                child: BaseIcon('${_loan['icon']}', size: 36, color: loanColor),
                              ),
                              PositionedDirectional(
                                start: 0,
                                bottom: 0,
                                child: Container(
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: p.surfaceContainer,
                                    border: Border.all(color: p.primary),
                                  ),
                                  child: BaseIcon('pen-2.outline', size: 14, color: p.primary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: space(2)),
                    Text('تغییر آیکون و رنگ', style: PoolatoTypography.vLabelSmall.copyWith(color: p.onSurfaceVariantLow)),
                  ],
                ),
                SizedBox(height: space(6)),
                BaseTextInputNew(
                  name: 'loanTitle',
                  label: 'عنوان',
                  required: true,
                  clearable: true,
                  placeholder: 'مثلا ماشین، مسکن، لپ‌تاپ',
                  value: '${_loan['title'] ?? ''}',
                  onChanged: (v) => _set('title', v),
                ),
                SizedBox(height: space(5)),
                // an input with the currency badge after it; the badge lines
                // up with the input box, not with its label
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: BaseTextInputNew(
                        name: 'loanAmount',
                        label: 'مبلغ هر قسط',
                        required: true,
                        direction: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        placeholder: formatNumberWithCommas('5000000'),
                        value: '${_loan['amount'] ?? ''}',
                        onChanged: _setAmount,
                      ),
                    ),
                    SizedBox(width: space(2)),
                    Semantics(
                      button: true,
                      label: 'واحد پولی',
                      child: GestureDetector(
                        key: const ValueKey('loan-currency'),
                        onTap: _openCurrency,
                        child: Container(
                          padding: EdgeInsets.all(space(3)),
                          decoration: box(),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [Text(_shownCurrency, style: inputText), SizedBox(width: space(2)), chevronDown()],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: space(5)),
                field(
                  fieldLabel('موعد اولین قسط', required: true),
                  Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3)),
                    decoration: box(),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            key: const ValueKey('loan-first-pay-date'),
                            behavior: HitTestBehavior.opaque,
                            onTap: _openDatePicker,
                            child: Row(
                              children: [
                                BaseIcon('calendar.outline', size: 20, color: p['input-icon']),
                                SizedBox(width: space(2)),
                                Flexible(child: Text(formatJalaaliFullDate('${_loan['firstPayDate']}'), style: inputText)),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(width: space(1)),
                        // RTL: right goes back a day, left goes forward
                        smallButton('loan-date-prev', 'روز قبل',
                            Transform.flip(flipX: true, child: BaseIcon('chevron-left', size: 16, color: p.onSurface)),
                            () => _shiftDate(-1)),
                        SizedBox(width: space(1)),
                        smallButton('loan-date-next', 'روز بعد', BaseIcon('chevron-left', size: 16, color: p.onSurface),
                            () => _shiftDate(1)),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: space(5)),
                field(
                  fieldLabel('بانک'),
                  Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: EdgeInsets.symmetric(vertical: space(1), horizontal: space(3)),
                    decoration: box(),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            key: const ValueKey('loan-bank'),
                            behavior: HitTestBehavior.opaque,
                            onTap: _openBankSelection,
                            child: Row(
                              children: [
                                if (bank != null) ...[
                                  Container(
                                    width: 28,
                                    height: 28,
                                    alignment: Alignment.center,
                                    decoration:
                                        BoxDecoration(shape: BoxShape.circle, color: p['bank-icon-background']),
                                    child: () {
                                      final logo = getBankLogoIcon(bank);
                                      return logo.isNotEmpty
                                          ? BaseIcon(logo, size: 20)
                                          : BaseIcon('credit-card', size: 20, color: p.onSurface);
                                    }(),
                                  ),
                                  SizedBox(width: space(2)),
                                ],
                                Expanded(
                                  child: Text(
                                    bank != null ? '${bank['nameFA']}' : 'انتخاب بانک (اختیاری)',
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                    style: inputText.copyWith(color: bank == null ? p['input-placeholder'] : null),
                                  ),
                                ),
                                if (bank == null) ...[SizedBox(width: space(2)), chevronDown()],
                              ],
                            ),
                          ),
                        ),
                        if (bank != null)
                          smallButton('loan-bank-clear', 'حذف بانک', BaseIcon('close', size: 20, color: p['input-icon']),
                              () => _set('counterparty', null)),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: space(5)),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: BaseTextInputNew(
                        name: 'loanCount',
                        label: 'تعداد اقساط',
                        required: true,
                        direction: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        supportsPersianDigits: true,
                        isNumber: true,
                        placeholder: '36',
                        value: '${_loan['totalPaymentsCount'] ?? ''}',
                        onChanged: (v) => _setCount('totalPaymentsCount', v),
                      ),
                    ),
                    SizedBox(width: space(3)),
                    Expanded(
                      child: BaseTextInputNew(
                        name: 'loanPaidCount',
                        label: 'پرداخت‌شده تا امروز',
                        direction: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        supportsPersianDigits: true,
                        isNumber: true,
                        placeholder: '0',
                        isError: _isPaidCountTooHigh,
                        value: '${_loan['paidCount'] ?? ''}',
                        onChanged: (v) => _setCount('paidCount', v),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: space(3)),
                field(
                  fieldLabel('تکرار اقساط'),
                  SizedBox(
                    height: 48,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: space(3)),
                          decoration: BoxDecoration(
                              color: p.surfaceContainerHigh, borderRadius: BorderRadius.circular(Radii.r3x)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              BaseIcon('repeat.outline', size: 18, color: p.onSurfaceVariant),
                              SizedBox(width: space(1.5)),
                              Text('هر', style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant)),
                            ],
                          ),
                        ),
                        SizedBox(width: space(2)),
                        Expanded(
                          child: Container(
                            decoration: box(),
                            clipBehavior: Clip.antiAlias,
                            child: Row(
                              children: [
                                _stepButton(p, '+', 'اضافه کردن', true, () => _stepEvery(1)),
                                Expanded(
                                  child: TextField(
                                    key: const ValueKey('loan-every'),
                                    controller: _everyController,
                                    focusNode: _everyFocus,
                                    keyboardType: TextInputType.number,
                                    textAlign: TextAlign.center,
                                    onChanged: _setEvery,
                                    style: PoolatoTypography.bodyLarge
                                        .copyWith(fontWeight: FontWeight.w700, color: p['input-text']),
                                    decoration: const InputDecoration(border: InputBorder.none, isCollapsed: true),
                                  ),
                                ),
                                _stepButton(p, '−', 'کم کردن', _every > 1, () => _stepEvery(-1)),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(width: space(2)),
                        Expanded(
                          child: Semantics(
                            button: true,
                            label: 'واحد تکرار',
                            child: GestureDetector(
                              key: const ValueKey('loan-repeat-unit'),
                              onTap: _openRepeatUnit,
                              child: Container(
                                padding: EdgeInsets.all(space(3)),
                                decoration: box(),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text('${(_paymentPeriod['period'] as Map?)?['name'] ?? ''}',
                                          style: inputText.copyWith(fontWeight: FontWeight.w700)),
                                    ),
                                    SizedBox(width: space(2)),
                                    chevronDown(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (summary != null) ...[
                  SizedBox(height: space(3)),
                  Container(
                    key: const ValueKey('loan-summary'),
                    padding: EdgeInsets.symmetric(vertical: space(2.5), horizontal: space(3)),
                    decoration:
                        BoxDecoration(color: p.surfaceContainerHigh, borderRadius: BorderRadius.circular(Radii.r3x)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(summary.total,
                            style: PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700, color: p.onSurface)),
                        SizedBox(height: space(0.5)),
                        Text(summary.schedule, style: PoolatoTypography.bodySmall.copyWith(color: p.onSurface)),
                        if (summary.paid.isNotEmpty) ...[
                          SizedBox(height: space(0.5)),
                          Text('${summary.paid}\n${summary.remaining}', style: label),
                        ],
                      ],
                    ),
                  ),
                ],
                if (_isPaidCountTooHigh) ...[
                  SizedBox(height: space(3)),
                  Text('قسط‌های پرداخت‌شده نمی‌تواند از تعداد اقساط بیشتر باشد.',
                      style: PoolatoTypography.bodySmall.copyWith(color: p.error)),
                ],
                SizedBox(height: space(5)),
                RemindersField(
                  reminders: _reminders,
                  onChanged: (list) => setState(() => _reminders = list),
                  subtitle: getLoanReminderSubtitle(_loan),
                  hint: 'این یادآورها برای هر قسط پرداخت‌نشده تکرار می‌شوند',
                  dueNoun: 'هر قسط',
                ),
                SizedBox(height: space(5)),
                field(
                  fieldLabel('توضیحات'),
                  TextField(
                    key: const ValueKey('loan-description'),
                    controller: _descriptionController,
                    minLines: 2,
                    maxLines: 2,
                    onChanged: (v) => _loan['description'] = v,
                    style: inputText,
                    decoration: InputDecoration(
                      hintText: 'مثلا شماره قرارداد یا شرایط خاص',
                      hintStyle: PoolatoTypography.bodyMedium.copyWith(color: p['input-placeholder']),
                      contentPadding: EdgeInsets.all(space(3)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(Radii.r3x),
                        borderSide: BorderSide(color: p['surface-outline-variant']),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(Radii.r3x),
                        borderSide: BorderSide(color: p.primary),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: space(6) + space(4)),
                // the submit button, plus the delete button when editing
                Row(
                  children: [
                    Expanded(
                      child: BaseButton(
                        key: const ValueKey('loan-submit'),
                        isBlock: true,
                        isLoading: _isSaving,
                        disabled: !_canSave,
                        loading: LoadingCircleTick(isLoadingComplete: _isSaveComplete),
                        onPressed: _saveLoan,
                        child: Text(_isEditing ? 'ویرایش تسهیلات' : 'افزودن تسهیلات'),
                      ),
                    ),
                    if (_isEditing) ...[
                      SizedBox(width: space(4)),
                      Semantics(
                        button: true,
                        label: 'حذف تسهیلات',
                        child: GestureDetector(
                          key: const ValueKey('loan-delete'),
                          onTap: _isDeleting ? null : _confirmDelete,
                          child: Container(
                            width: 48,
                            height: 48,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF858585)),
                            child: _isDeleting
                                ? LoadingCircleTick(isLoadingComplete: _isDeleteComplete)
                                : const BaseIcon('trash-bin', size: 24, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepButton(PoolatoColors p, String text, String label, bool enabled, VoidCallback onTap) => Semantics(
        button: true,
        enabled: enabled,
        label: label,
        child: GestureDetector(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 36,
            child: Center(
              child: Text(text,
                  style: TextStyle(fontFamily: kFontFamily, fontSize: 18, color: enabled ? p.onSurface : p.disabled)),
            ),
          ),
        ),
      );
}
