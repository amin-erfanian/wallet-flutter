// Port of components/view-component/add-transaction/
// credit-repayment.component.vue: how a purchase from a credit wallet is paid
// back. Give it the wallet's id as its key: another wallet starts over.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../composables/use_main_currency.dart';
import '../../../constants/credit_wallets.dart';
import '../../../stores/resource/resource_notifier.dart';
import '../../../stores/shared/shared_notifier.dart';
import '../../../stores/transaction/transaction_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/credit_bill_utilities.dart';
import '../../../utilities/credit_repayment_utilities.dart';
import '../../../utilities/credit_wallet_utilities.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';
import '../../common/base/base_expand.dart';
import '../../common/base/base_icon.dart';
import '../../common/base/base_tab_switcher.dart';
import '../../common/base/base_text_input_new.dart';
import '../../shared/resource_bottom_sheet_component.dart';

class CreditRepaymentField extends ConsumerStatefulWidget {
  const CreditRepaymentField({
    super.key,
    required this.wallet,
    required this.amount,
    required this.currency,
    required this.date,
    required this.onChanged,
    this.initial,
    this.transactionId,
  });

  final Map<String, dynamic> wallet;

  /// as typed, with commas, in [currency]
  final String amount;

  /// the unit the amounts are typed and shown in
  final String currency;
  final String date;

  /// The choices to start from; null or another wallet's starts over.
  final CreditRepayment? initial;

  /// Called with every change, and once at the start (while building, so it
  /// may only store them).
  final ValueChanged<CreditRepayment> onChanged;

  /// the purchase being edited: it doesn't count as already used credit
  final Object? transactionId;

  @override
  ConsumerState<CreditRepaymentField> createState() => _CreditRepaymentFieldState();
}

class _CreditRepaymentFieldState extends ConsumerState<CreditRepaymentField> {
  late final List<String> _kinds;
  late final List<int> _countOptions;
  late String _kind;
  late int _count;
  late String _dueOn;
  String _downPayment = '';
  String _installmentAmount = '';
  Map<String, dynamic>? _source;

  Map get _credit => widget.wallet['credit'] as Map;
  num get _purchaseAmount => toAmountNumber(widget.amount);
  num get _downPaymentNumber => toAmountNumber(_downPayment);
  bool get _isMonthly => _kind == creditMonthly;

  CreditRepayment get _repayment => CreditRepayment(
        walletId: widget.wallet['id'],
        kind: _kind,
        count: _count,
        dueOn: _dueOn,
        downPayment: _downPayment,
        installmentAmount: _installmentAmount,
        source: _source,
      );

  @override
  void initState() {
    super.initState();
    final initial = widget.initial?.walletId == widget.wallet['id'] ? widget.initial : null;

    // an edited purchase keeps its kind and count, also when the wallet
    // doesn't offer them anymore
    _kinds = {...getCreditKinds(_credit), if (initial != null) initial.kind}.toList();
    _kind = initial?.kind ?? _kinds.first;
    final counts = _credit[creditInstallment] is Map ? _credit[creditInstallment]['counts'] : null;
    _countOptions = {
      if (counts is List)
        for (final count in counts) creditInt(count, 1),
      if ((initial?.count ?? 0) > 0) initial!.count!,
    }.toList()
      ..sort();
    _count = (initial?.count ?? 0) > 0 ? initial!.count! : (_countOptions.firstOrNull ?? 1);
    _dueOn = initial?.dueOn ?? dueOnMonthStart;
    _source = initial != null ? initial.source : _findDefaultSource();
    _downPayment = initial?.downPayment ?? '';
    _installmentAmount = initial?.installmentAmount ?? '';
    if (_installmentAmount.isEmpty) _suggestAmounts();
    widget.onChanged(_repayment);
  }

  @override
  void didUpdateWidget(CreditRepaymentField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (toAmountNumber(oldWidget.amount) != _purchaseAmount) {
      _suggestAmounts();
      widget.onChanged(_repayment);
    }
  }

  void _update(VoidCallback change) {
    setState(change);
    widget.onChanged(_repayment);
  }

  Map<String, dynamic>? _findDefaultSource() {
    bool isUsable(Map<String, dynamic>? r) => r != null && r['currency'] == widget.wallet['currency'];
    final defaultResource = ref.read(defaultResourceProvider);
    if (isUsable(defaultResource)) return defaultResource;
    return ref.read(sortedResourcesProvider).where(isUsable).firstOrNull;
  }

  // what's left after the down payment, in equal parts with no fee; the user
  // then types the real amount when the service adds one
  void _suggestInstallmentAmount() {
    final rest = _purchaseAmount - _downPaymentNumber;
    final length = getInstallmentsCount(_count, _downPaymentNumber);
    _installmentAmount = rest > 0 ? formatNumberWithCommas((rest / length).ceil()) : '';
  }

  // a new amount or count starts over from equal parts
  void _suggestAmounts() {
    _downPayment =
        _purchaseAmount != 0 && _count > 1 ? formatNumberWithCommas((_purchaseAmount / _count).ceil()) : '';
    _suggestInstallmentAmount();
  }

  void _setCount(int count) {
    if (count == _count) return;
    _update(() {
      _count = count;
      _suggestAmounts();
    });
  }

  void _setDownPayment(String rawValue) {
    final value = parseTypedAmount(rawValue);
    if (value == null || toAmountNumber(value) > _purchaseAmount || value == _downPayment) return;
    _update(() {
      _downPayment = value;
      _suggestInstallmentAmount();
    });
  }

  void _setInstallmentAmount(String rawValue) {
    final value = parseTypedAmount(rawValue);
    if (value != null) _update(() => _installmentAmount = value);
  }

  Future<void> _pickSource() async {
    final picked = await showResourceBottomSheet(
      context,
      title: 'پیش‌پرداخت از',
      walletCurrencies: ['${widget.wallet['currency']}'],
      selectedResource: _source,
    );
    if (picked != null && mounted) _update(() => _source = picked);
  }

  // what's left of this credit without this purchase, in the shown unit
  num? _remaining() {
    final id = widget.transactionId;
    final statement = id == null
        ? ref.watch(creditStatementsProvider)[widget.wallet['id']]
        : getCreditStatement(widget.wallet, [
            for (final t in ref.watch(transactionProvider.select((s) => s.transactionList)))
              if (t['id'] != id && !(t['credit'] is Map && t['credit']['purchaseId'] == id)) t,
          ]);
    final own = statement?.kinds[_kind];
    return own == null ? null : ref.watch(mainCurrencyProvider).mainUnitAmount(own.remaining, widget.wallet['currency']);
  }

  // a number that can be negative, kept in one piece in the RTL line
  static String _signed(num amount) => '\u2066${formatNumberWithCommas(jsNum(amount))}\u2069';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final purchaseAmount = _purchaseAmount;
    final plan = purchaseAmount == 0
        ? null
        : getRepaymentPlan(_repayment, amount: purchaseAmount, date: widget.date);
    final remaining = _remaining();
    // the down payment is given back right away
    final usedAmount = _isMonthly ? purchaseAmount : purchaseAmount + (plan?.fee ?? 0) - _downPaymentNumber;

    final small = PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant);
    final value = small.copyWith(fontWeight: FontWeight.w700, color: p.onSurface);

    final installments = [for (final i in plan?.credit?['installments'] as List? ?? const []) i as Map];
    // the rows open and close too, when the count changes: there's one for
    // each installment of the longest plan
    final rowsCount = math.max(installments.length, _countOptions.lastOrNull ?? 0);
    Widget scheduleRow(String date, String label, num amount, {required bool isLast}) => Container(
          padding: EdgeInsets.symmetric(vertical: space(1.5)),
          decoration: isLast ? null : BoxDecoration(border: Border(bottom: BorderSide(color: p.surfaceContainerHigh))),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: formatDueDay(date), style: TextStyle(color: p.onSurface)),
                    TextSpan(text: ' · $label'),
                  ]),
                  style: small,
                ),
              ),
              SizedBox(width: space(2)),
              Text(formatNumberWithCommas(amount), style: value),
            ],
          ),
        );

    Widget boxLine(String label, String text, TextStyle style) =>
        Padding(padding: EdgeInsets.only(bottom: space(1)), child: _line(label, text, small, style));

    final children = <Widget>[
      Text('روش بازپرداخت', style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
      if (_kinds.length > 1)
        BaseTabSwitcher(
          tabs: [for (final kind in _kinds) (key: kind, label: creditKindLabels[kind] ?? kind)],
          value: _kind,
          onChanged: (kind) => _update(() => _kind = kind),
        ),
      BaseExpand(
        isOpen: !_isMonthly,
        builder: () => columnWithGaps(space(3), [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('تعداد اقساط', style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
              SizedBox(height: space(1.5)),
              _countButtons(p),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('سررسید اقساط', style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
              SizedBox(height: space(1.5)),
              BaseTabSwitcher(
                tabs: [for (final e in creditDueOnLabels.entries) (key: e.key, label: e.value)],
                value: _dueOn,
                onChanged: (dueOn) => _update(() => _dueOn = dueOn),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _amountInput(p, 'creditDownPayment', 'پیش‌پرداخت', _downPayment, _setDownPayment)),
              SizedBox(width: space(2)),
              Expanded(
                child: _amountInput(
                    p, 'creditInstallmentAmount', 'مبلغ هر قسط', _installmentAmount, _setInstallmentAmount),
              ),
            ],
          ),
          BaseExpand(
            isOpen: _downPaymentNumber != 0,
            builder: () => BaseTextInputNew(
              name: 'creditDownPaymentSource',
              readOnly: true,
              onTap: _pickSource,
              label: 'پیش‌پرداخت از',
              placeholder: 'انتخاب کنید',
              value: '${_source?['name'] ?? ''}',
              append: RotatedBox(quarterTurns: 3, child: BaseIcon('arrow-left', size: 24, color: p.onSurface)),
              onChanged: (_) {},
            ),
          ),
          BaseExpand(
            isOpen: plan?.error != null,
            builder: () => Text(plan!.error!, style: PoolatoTypography.bodySmall.copyWith(color: p.error)),
          ),
          BaseExpand(
            isOpen: plan?.error == null && (_downPaymentNumber != 0 || installments.isNotEmpty),
            builder: () => Column(
              children: [
                BaseExpand(
                  isOpen: _downPaymentNumber != 0,
                  builder: () => scheduleRow(widget.date, 'پیش‌پرداخت', _downPaymentNumber, isLast: installments.isEmpty),
                ),
                for (var i = 0; i < rowsCount; i++)
                  BaseExpand(
                    isOpen: i < installments.length,
                    builder: () => scheduleRow(
                      '${installments[i]['dueDate']}',
                      'قسط ${i + 1} از ${installments.length}',
                      installments[i]['amount'] as num,
                      isLast: i == installments.length - 1,
                    ),
                  ),
              ],
            ),
          ),
        ]),
      ),
      Container(
        padding: EdgeInsets.symmetric(vertical: space(2.5), horizontal: space(3)),
        decoration: BoxDecoration(color: p.surfaceContainerLow, borderRadius: BorderRadius.circular(Radii.r3x)),
        child: Column(
          children: [
            BaseExpand(
              isOpen: _isMonthly,
              builder: () => boxLine('سررسید', formatDueDay(getMonthStart(widget.date, 1)), value),
            ),
            BaseExpand(
              isOpen: !_isMonthly && plan?.credit != null,
              builder: () => Column(
                children: [
                  boxLine('مجموع پرداختی', formatNumberWithCommas(jsNum(purchaseAmount + plan!.fee)), value),
                  BaseExpand(
                    isOpen: plan.fee != 0,
                    builder: () =>
                        boxLine('سود / کارمزد', formatNumberWithCommas(plan.fee), value.copyWith(color: p.error)),
                  ),
                ],
              ),
            ),
            if (remaining != null)
              _line(
                'اعتبار ${creditKindLabels[_kind]} باقی‌مانده',
                '${usedAmount != 0 ? '${_signed(remaining)} ← ' : ''}${_signed(remaining - usedAmount)}',
                small,
                value.copyWith(color: usedAmount > remaining ? p.error : p.success),
              ),
          ],
        ),
      ),
      BaseExpand(
        isOpen: !_isMonthly && plan?.credit != null,
        builder: () => Text(
          '${_downPaymentNumber != 0 ? 'پیش‌پرداخت به‌صورت انتقال از ${_source != null ? '«${_source!['name']}»' : 'کیف پول انتخابی'} ثبت می‌شود و ' : ''}'
          'هر قسط به قبض ماه خودش در ${widget.wallet['name']} اضافه می‌شود.',
          style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant),
        ),
      ),
    ];

    return Container(
      key: const ValueKey('credit-repayment'),
      padding: EdgeInsets.all(space(3.5)),
      decoration: BoxDecoration(
        border: Border.all(color: p['surface-outline-variant']),
        borderRadius: BorderRadius.circular(space(4)),
      ),
      child: columnWithGaps(space(3), children),
    );
  }

  Widget _line(String label, String text, TextStyle labelStyle, TextStyle valueStyle) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: labelStyle)),
          SizedBox(width: space(2)),
          Text(text, style: valueStyle),
        ],
      );

  Widget _amountInput(PoolatoColors p, String name, String label, String value, ValueChanged<String> onChanged) =>
      BaseTextInputNew(
        name: name,
        label: label,
        direction: TextDirection.ltr,
        keyboardType: TextInputType.number,
        placeholder: '0',
        value: value,
        onChanged: onChanged,
        append: Text(widget.currency, style: TextStyle(fontFamily: kFontFamily, fontSize: 11, color: p.onSurfaceVariant)),
      );

  // as many equal columns (72px or more) as fit
  Widget _countButtons(PoolatoColors p) => LayoutBuilder(builder: (context, constraints) {
        final gap = space(2);
        final fit = ((constraints.maxWidth + gap) / (72 + gap)).floor();
        final columns = math.max(1, math.min(fit, _countOptions.length));
        final width = ((constraints.maxWidth - gap * (columns - 1)) / columns).floorToDouble();
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final option in _countOptions)
              Semantics(
                button: true,
                selected: option == _count,
                child: GestureDetector(
                  key: ValueKey('repayment-count-$option'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _setCount(option),
                  child: Container(
                    width: width,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(color: option == _count ? p.onSurface : p['surface-outline-variant']),
                      borderRadius: BorderRadius.circular(Radii.r3x),
                    ),
                    child: Text(
                      '$option قسط',
                      style: PoolatoTypography.vLabelMedium.copyWith(
                        color: option == _count ? p.onSurface : p.onSurfaceVariant,
                        fontWeight: option == _count ? FontWeight.w700 : null,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      });
}
