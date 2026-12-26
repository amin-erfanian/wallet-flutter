// Port of components/view-component/tools/loan/installment-sheet.vue: one
// installment of a loan (the arrows move to the others), in one of three
// states that fade into each other: due (its amount and due date; «پرداخت
// شد» or edit the amount), editing its own amount, or paid (the recorded
// transaction, or recording one: add transaction filled in as an اقساط
// expense in the loan's currency; back to unpaid, which deletes the
// recorded transaction after a confirmation). Amounts show in the main one
// of toman and rial and are saved in the loan's own unit.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../constants/jalaali_data.dart';
import '../../../../index_db/transactions.dart' show idbGetPopulatedTransaction, idbGetTransactionById;
import '../../../../modules/event_bus/event_bus.dart';
import '../../../../stores/category/category_notifier.dart';
import '../../../../stores/loan/loan_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/get_formatted_date.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/loan_installments_utilities.dart';
import '../../../../utilities/loan_overview_utilities.dart' show daysFromToday;
import '../../../../utilities/loan_schedule_utilities.dart';
import '../../../../utilities/persian_to_english_digits_utilities.dart';
import '../../../../views/add_transaction/add_transaction_view.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';
import '../../../common/base/base_icon.dart';
import '../../../general/confirmation_modal.dart';
import '../../transactions/edit_transaction/edit_transaction.dart';

Future<void> showInstallmentSheet(BuildContext context, {required Object? loanId, required int installmentNumber}) =>
    showPoolatoSheet<void>(
      context,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => InstallmentSheet(loanId: loanId, installmentNumber: installmentNumber),
    );

class InstallmentSheet extends ConsumerStatefulWidget {
  const InstallmentSheet({super.key, required this.loanId, this.installmentNumber = 1});

  final Object? loanId;

  /// the installment opened first; the arrows move to others of the loan
  final int installmentNumber;

  @override
  ConsumerState<InstallmentSheet> createState() => _InstallmentSheetState();
}

class _InstallmentSheetState extends ConsumerState<InstallmentSheet> {
  late int _number = widget.installmentNumber;
  bool _isEditingAmount = false;

  Rec? _transaction;
  bool _isTransactionLoading = false;
  Object? _loadedFor;

  bool _isAddingTransaction = false;
  bool _isReverting = false;
  bool _isMarkingPaid = false;
  bool _isSavingAmount = false;
  String _editedAmount = '';
  final TextEditingController _amountController = TextEditingController();
  final FocusNode _amountFocus = FocusNode();

  @override
  void dispose() {
    _amountController.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  void _moveTo(int n) => setState(() {
        _number = n;
        _isEditingAmount = false;
      });

  Rec? get _loan => ref.read(loanProvider).loanById(widget.loanId);

  MainCurrency get _main => ref.read(mainCurrencyProvider);

  // shown: a toman loan's installment in rial when rial is the main
  // currency, and back. It's edited in the shown unit too, then saved in the
  // loan's own
  num _inShownUnit(Rec loan, Object? value) {
    final n = jsNumber(removeCommas('${value ?? 0}'));
    final shown = jsNumber(_main.toMainUnit(n.isNaN ? 0 : n, loan['currency']).amount);
    return jsNum(jsRound((shown.isNaN ? 0 : shown) * 100) / 100);
  }

  String _shownCurrency(Rec loan) => '${_main.mainUnitOf(loan['currency']) ?? ''}';

  Object? _inLoanUnit(Rec loan, Object? value) {
    final shown = _shownCurrency(loan);
    if (shown == loan['currency']) return value;
    final n = jsNumber(removeCommas('${value ?? 0}'));
    final converted = _main.convertToCurrency(n.isNaN ? 0 : n, shown, loan['currency']);
    return formatNumberWithCommas(jsNumberToString(jsNum(jsRound(converted * 100) / 100)));
  }

  String _dayAndMonth(String date) {
    final p = date.split('/').map((s) => int.tryParse(s) ?? 0).toList();
    return '${p[2]} ${p[1] >= 1 && p[1] <= 12 ? JALAALI_MONTH_NAMES[p[1] - 1] : ''}';
  }

  // a deleted transaction counts as none: the user can record it again
  Future<void> _loadTransaction(Object? transactionId, {bool force = false}) async {
    if (!force && _loadedFor == transactionId) return;
    _loadedFor = transactionId;
    if (!jsTruthy(transactionId)) {
      if (_transaction != null) setState(() => _transaction = null);
      return;
    }
    setState(() => _isTransactionLoading = true);
    try {
      final stored = await idbGetTransactionById('$transactionId');
      final populated = stored != null && stored['isDeleted'] != true ? await idbGetPopulatedTransaction(stored) : null;
      if (mounted) setState(() => _transaction = populated);
    } catch (error) {
      debugPrint('$error');
      if (mounted) setState(() => _transaction = null);
    } finally {
      if (mounted) setState(() => _isTransactionLoading = false);
    }
  }

  Future<void> _openTransaction(Rec loan) async {
    await showEditTransaction(context, _transaction!, forceCurrency: '${loan['currency']}');
    // it may have been edited or deleted there
    if (mounted) await _loadTransaction(_loadedFor, force: true);
  }

  // recording it opens the add-transaction sheet, filled in: an expense of
  // this amount in the اقساط category, in the loan's currency. The user
  // picks the wallet; one in another currency is refused there. The amount
  // goes as a settlement in the loan's own unit
  Future<void> _openAddTransaction(Rec loan, Object? amount) async {
    final loanAmount = removeCommas(amount);
    Rec? category;
    for (final c in ref.read(categoryProvider).categories) {
      if (c['name'] == 'اقساط') {
        category = c;
        break;
      }
    }
    final prefill = <String, dynamic>{
      'type': 'expense',
      'amount': _main.toMainUnit(loanAmount, loan['currency']).amount,
      'settlement': {'amount': loanAmount, 'currency': loan['currency']},
      'category': category,
      'description': '${loan['title']} - قسط $_number',
    };
    final number = _number;
    await showAddTransaction(
      context,
      prefill: prefill,
      forceCurrency: '${loan['currency']}',
      onTransactionAdded: (_, saved) => _linkTransaction(loan, number, saved),
    );
  }

  Future<void> _linkTransaction(Rec loan, int number, Rec? saved) async {
    if (saved == null || !jsTruthy(saved['id'])) return;
    if (mounted) setState(() => _isAddingTransaction = true);
    try {
      await ref.read(loanProvider.notifier).linkInstallmentTransaction(loan['id'], number, '${saved['id']}');
    } catch (error) {
      // the store shows what went wrong
      debugPrint('$error');
    } finally {
      if (mounted) setState(() => _isAddingTransaction = false);
    }
  }

  Future<void> _revert(Rec loan) async {
    setState(() => _isReverting = true);
    try {
      final isAllowed = await ref
          .read(loanProvider.notifier)
          .markInstallmentUnpaid(loan['id'], _number, deleteTransaction: _transaction != null);
      if (!isAllowed) eventBus.publish(AppEvents.premiumPurchase, 'loan');
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) setState(() => _isReverting = false);
    }
  }

  Future<void> _handleRevertClick(Rec loan) async {
    if (_transaction == null) return _revert(loan);
    await showConfirmationModal(
      context,
      variant: ConfirmationVariant.danger,
      title: 'وضعیت قسط به پرداخت نشده تغییر کند؟',
      hint: 'تراکنش ثبت شده‌ی این قسط حذف و مبلغش به حساب برمی‌گردد.',
      confirmText: 'تغییر وضعیت',
      cancelText: 'انصراف',
      onConfirm: () => _revert(loan),
    );
  }

  Future<void> _markPaid(Rec loan) async {
    setState(() => _isMarkingPaid = true);
    try {
      await ref.read(loanProvider.notifier).togglePayment(loan['id'], _number, true);
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) setState(() => _isMarkingPaid = false);
    }
  }

  void _startEditingAmount(Rec loan, Object? amount) {
    _editedAmount = formatNumberWithCommas(jsNumberToString(_inShownUnit(loan, amount)));
    _amountController.text = _editedAmount;
    setState(() => _isEditingAmount = true);
    // the field exists only once the edit state has faded in
    Future<void>.delayed(const Duration(milliseconds: 360), () {
      if (mounted && _isEditingAmount) _amountFocus.requestFocus();
    });
  }

  void _setEditedAmount(String raw) {
    final value = persianToEnglishDigits(removeCommas(raw) ?? '');
    if (RegExp(r'^(?!0)[0-9]*$').hasMatch(value) && value.length <= 15) {
      _editedAmount = value.isNotEmpty ? formatNumberWithCommas(value) : '';
    }
    // keeps the field as the state says, also after a refused character
    _amountController.value =
        TextEditingValue(text: _editedAmount, selection: TextSelection.collapsed(offset: _editedAmount.length));
    setState(() {});
  }

  String _amountDifference(Rec loan) {
    if (_editedAmount.isEmpty) return '';
    final difference = jsNumber(removeCommas(_editedAmount)) - _inShownUnit(loan, loan['amount']);
    if (difference == 0) return 'برابر مبلغ قسط';
    final size =
        '${formatNumberWithCommas(jsNum(jsRound(difference.abs() * 100) / 100))} ${_shownCurrency(loan)}';
    return difference > 0 ? '$size بیشتر از مبلغ قسط' : '$size کمتر از مبلغ قسط';
  }

  Future<void> _saveAmount(Rec loan) async {
    setState(() => _isSavingAmount = true);
    try {
      await ref
          .read(loanProvider.notifier)
          .setInstallmentAmount(loan['id'], _number, '${_inLoanUnit(loan, _editedAmount)}');
      if (mounted) setState(() => _isEditingAmount = false);
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) setState(() => _isSavingAmount = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final loan = ref.watch(loanProvider.select((s) => s.loanById(widget.loanId)));
    ref.watch(mainCurrencyProvider);
    if (loan == null) return const SizedBox.shrink();

    final totalCountNumber = jsNumber(loan['totalPaymentsCount']);
    final totalCount = totalCountNumber.isNaN ? 0 : totalCountNumber.toInt();
    final details = getInstallmentDetails(loan, _number);
    final isPaid = (loan['paidPayments'] as List? ?? const []).contains(_number);
    final amount = jsTruthy(details['amount']) ? details['amount'] : loan['amount'];
    final shownAmount = formatNumberWithCommas(_main.toMainUnit(amount, loan['currency']).amount);
    final shownCurrency = _shownCurrency(loan);
    final dueDate = getInstallmentDate(loan, _number);
    final subtitle = [loan['title'], (loan['counterparty'] as Map?)?['name']].where(jsTruthy).join(' · ');
    final daysToDue = daysFromToday(dueDate);
    final dueStatus = daysToDue < 0 ? '${-daysToDue} روز دیرکرد' : (daysToDue == 0 ? 'امروز' : '$daysToDue روز دیگر');

    // the transaction of a paid installment
    final wantedTransactionId = isPaid ? details['transactionId'] : null;
    if (wantedTransactionId != _loadedFor) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadTransaction(wantedTransactionId);
      });
    }

    final muted = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);
    Widget label(Widget child) => Padding(
          padding: EdgeInsets.fromLTRB(space(1), 0, space(1), space(1.5)),
          child: DefaultTextStyle.merge(style: muted, child: child),
        );

    Widget navButton(int step) {
      final enabled = step < 0 ? _number > 1 : _number < totalCount;
      return Semantics(
        button: true,
        enabled: enabled,
        label: step < 0 ? 'قسط قبلی' : 'قسط بعدی',
        child: GestureDetector(
          key: ValueKey('installment-${step < 0 ? 'prev' : 'next'}'),
          onTap: enabled ? () => _moveTo(_number + step) : null,
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.surfaceContainer,
              border: Border.all(color: p['surface-outline-variant']),
            ),
            child: Transform.flip(
              flipX: step < 0,
              child: BaseIcon('chevron-left', size: 18, color: enabled ? p.onSurface : p.disabled),
            ),
          ),
        ),
      );
    }

    Widget amountBox({required Widget child, bool active = false}) => Container(
          height: 56,
          padding: EdgeInsets.symmetric(horizontal: space(3.5)),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            borderRadius: BorderRadius.circular(space(3)),
            border: Border.all(color: active ? p.primary : p['surface-outline-variant'], width: active ? 2 : 1),
          ),
          child: Row(
            children: [
              Expanded(child: child),
              SizedBox(width: space(2)),
              Text(shownCurrency, style: muted),
            ],
          ),
        );

    const amountStyle = TextStyle(fontFamily: kFontFamily, fontSize: 22, fontWeight: FontWeight.w700, height: 32 / 22);

    Widget state;
    if (isPaid) {
      state = Column(
        key: ValueKey('paid-$_number'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: EdgeInsets.symmetric(vertical: space(3.5), horizontal: space(4)),
            decoration: BoxDecoration(color: p['success-container'], borderRadius: BorderRadius.circular(space(4))),
            child: Column(
              children: [
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: shownAmount),
                    TextSpan(text: ' $shownCurrency', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                  ]),
                  style: TextStyle(
                      fontFamily: kFontFamily, fontSize: 26, fontWeight: FontWeight.w700, height: 36 / 26, color: p.onSurface),
                ),
                SizedBox(height: space(1.5)),
                Text('سررسید ${formatJalaaliFullDate(dueDate)}', style: muted),
                SizedBox(height: space(1.5)),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
                  decoration: BoxDecoration(
                      color: p.success.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(999)),
                  child: Text(
                    jsTruthy(details['paidAt']) ? 'پرداخت شد · ${_dayAndMonth('${details['paidAt']}')}' : 'پرداخت شد',
                    style: TextStyle(
                        fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p['on-success-container']),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: space(4)),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: _transaction != null
                ? Column(
                    key: const ValueKey('transaction'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [label(const Text('تراکنش ثبت شده')), _transactionRow(p, loan)],
                  )
                : !_isTransactionLoading
                    ? Container(
                        key: const ValueKey('ask'),
                        padding: EdgeInsets.all(space(3.5)),
                        decoration: BoxDecoration(
                            color: p.surfaceContainerLowest, borderRadius: BorderRadius.circular(space(4))),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                BaseIcon('receipt', size: 20, color: p.onSurface),
                                SizedBox(width: space(2.5)),
                                Text('تراکنشش را هم ثبت کنیم؟',
                                    style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                              ],
                            ),
                            SizedBox(height: space(3)),
                            BaseButton(
                              key: const ValueKey('installment-add-transaction'),
                              variant: ButtonVariant.outline,
                              isBlock: true,
                              isLoading: _isAddingTransaction,
                              onPressed: () => _openAddTransaction(loan, amount),
                              child: const Text('ثبت تراکنش این قسط'),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('loading')),
          ),
          const Spacer(),
          BaseButton(
            key: const ValueKey('installment-revert'),
            variant: ButtonVariant.text,
            isBlock: true,
            isLoading: _isReverting,
            onPressed: () => _handleRevertClick(loan),
            child: const Text('تغییر وضعیت به پرداخت نشده'),
          ),
        ],
      );
    } else if (_isEditingAmount) {
      final canSaveAmount =
          _editedAmount.isNotEmpty && jsNumber(removeCommas(_editedAmount)) != _inShownUnit(loan, amount);
      state = Column(
        key: ValueKey('edit-$_number'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          label(const Text('مبلغ این قسط')),
          amountBox(
            active: true,
            child: TextField(
              key: const ValueKey('installment-amount'),
              controller: _amountController,
              focusNode: _amountFocus,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              onChanged: _setEditedAmount,
              style: amountStyle.copyWith(color: p.onSurface),
              decoration: const InputDecoration(border: InputBorder.none, isCollapsed: true),
            ),
          ),
          // always there, so the hint appearing doesn't move the rest
          Container(
            constraints: const BoxConstraints(minHeight: 20),
            margin: EdgeInsets.fromLTRB(space(1), space(1.5), space(1), 0),
            child: Text(_amountDifference(loan), style: muted),
          ),
          SizedBox(height: space(4)),
          label(const Text('سررسید')),
          Container(
            height: 48,
            padding: EdgeInsets.symmetric(horizontal: space(3.5)),
            alignment: AlignmentDirectional.centerStart,
            decoration: BoxDecoration(
              color: p.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(space(3)),
              border: Border.all(color: p['surface-outline-variant']),
            ),
            child: Text(formatJalaaliFullDate(dueDate),
                style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant)),
          ),
          const Spacer(),
          BaseButton(
            key: const ValueKey('installment-save-amount'),
            isBlock: true,
            isLoading: _isSavingAmount,
            disabled: !canSaveAmount,
            onPressed: () => _saveAmount(loan),
            child: const Text('ذخیره مبلغ'),
          ),
          SizedBox(height: space(1)),
          BaseButton(
            variant: ButtonVariant.text,
            isBlock: true,
            onPressed: () => setState(() => _isEditingAmount = false),
            child: const Text('انصراف'),
          ),
        ],
      );
    } else {
      final isLate = daysToDue < 0;
      state = Column(
        key: ValueKey('due-$_number'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          label(const Text('مبلغ قسط')),
          amountBox(child: Text(shownAmount, style: amountStyle.copyWith(color: p.onSurface))),
          SizedBox(height: space(4)),
          label(Text.rich(TextSpan(children: [
            const TextSpan(text: 'سررسید '),
            TextSpan(
              text: '($dueStatus)',
              style: TextStyle(fontWeight: FontWeight.w500, color: isLate ? p.error : null),
            ),
          ]))),
          Container(
            height: 48,
            padding: EdgeInsets.symmetric(horizontal: space(3.5)),
            decoration: BoxDecoration(
              color: isLate ? p.error.withValues(alpha: 0.06) : p.surfaceContainer,
              borderRadius: BorderRadius.circular(space(3)),
              border: Border.all(color: isLate ? p.error.withValues(alpha: 0.35) : p['surface-outline-variant']),
            ),
            child: Row(
              children: [
                BaseIcon('calendar.outline', size: 18, color: isLate ? p.error : p.onSurface),
                SizedBox(width: space(2.5)),
                Text(formatJalaaliFullDate(dueDate),
                    style: PoolatoTypography.bodyMedium.copyWith(color: isLate ? p.error : p.onSurface)),
              ],
            ),
          ),
          SizedBox(height: space(4)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: space(1)),
            child: Text(
              'با «پرداخت شد» فقط وضعیت قسط ثبت می‌شود. تراکنش را بعد از آن، در صورت نیاز، ثبت کنید.',
              style: muted,
            ),
          ),
          const Spacer(),
          BaseButton(
            key: const ValueKey('installment-mark-paid'),
            isBlock: true,
            prependIcon: 'tick',
            isLoading: _isMarkingPaid,
            onPressed: () => _markPaid(loan),
            child: const Text('پرداخت شد'),
          ),
          SizedBox(height: space(1)),
          BaseButton(
            key: const ValueKey('installment-edit-amount'),
            variant: ButtonVariant.text,
            isBlock: true,
            onPressed: () => _startEditingAmount(loan, amount),
            child: const Text('ویرایش مبلغ'),
          ),
        ],
      );
    }

    // the same height in every state, so moving between them or between
    // installments doesn't resize the sheet; it shrinks with the keyboard
    final media = MediaQuery.of(context);
    final minHeight = (media.size.height - media.viewInsets.bottom) * 0.7;

    return Container(
      color: p.surfaceContainer,
      height: minHeight,
      padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(5)),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                navButton(-1),
                Expanded(
                  child: Column(
                    children: [
                      Text('قسط $_number از $totalCount',
                          key: const ValueKey('installment-title'),
                          style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
                      Text(subtitle, textAlign: TextAlign.center, style: muted),
                    ],
                  ),
                ),
                navButton(1),
              ],
            ),
            SizedBox(height: space(4)),
            // the states fade into each other instead of jumping
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0, 0.02), end: Offset.zero).animate(animation),
                    child: child,
                  ),
                ),
                layoutBuilder: (current, previous) => Stack(children: [...previous, ?current]),
                // a state fills the sheet's height, so its buttons sit at the
                // bottom; a taller one scrolls
                child: LayoutBuilder(
                  key: state.key,
                  builder: (context, constraints) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: constraints.maxHeight),
                      child: IntrinsicHeight(child: state),
                    ),
                  ),
                ),
              ),
            ),
          ],
      ),
    );
  }

  Widget _transactionRow(PoolatoColors p, Rec loan) {
    final t = _transaction!;
    final resource = t['resource'] as Map?;
    final category = t['category'] as Map?;
    final shown = _main.toMainUnit(t['amount'], jsTruthy(t['currency']) ? t['currency'] : resource?['currency']);
    return GestureDetector(
      key: const ValueKey('installment-transaction'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _openTransaction(loan),
      child: Container(
        padding: EdgeInsets.all(space(3)),
        decoration: BoxDecoration(color: p.surfaceContainerLowest, borderRadius: BorderRadius.circular(space(3))),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.surfaceContainer),
              child: BaseIcon('receipt', size: 20, color: p.onSurfaceVariant),
            ),
            SizedBox(width: space(3)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(jsTruthy(category?['name']) ? '${category!['name']}' : 'اقساط',
                      style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                  Text(
                    '${jsTruthy(resource?['name']) ? resource!['name'] : 'حساب حذف‌شده'} · ${formatJalaaliFullDate(t['date'] as String?, showDayName: false)}',
                    style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            SizedBox(width: space(3)),
            Text(formatNumberWithCommas(shown.amount),
                softWrap: false, style: PoolatoTypography.vTitleSmall.copyWith(color: p.error)),
            SizedBox(width: space(3)),
            BaseIcon('chevron-left', size: 18, color: p.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
