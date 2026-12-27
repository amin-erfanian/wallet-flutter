// Port of components/view-component/tools/debt/debt-settle-sheet.vue:
// settles one currency's balance with a contact, with money (the sheet
// closes with the row, and the caller opens the transfer sheet for it) or
// without (an offsetting debt/claim, up to the row's amount).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../stores/debt/debt_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/contact_balances.dart' show ConsolidatedBalance;
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/jalaali_calculations.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/persian_to_english_digits_utilities.dart';
import '../../../common/base/base_bottom_sheet.dart';
import '../../../common/base/base_button.dart';
import '../../../common/base/base_icon.dart';
import '../../../general/loading_circle_tick.dart';

/// Opens the sheet for one row of [contact]'s balance ([item].amount
/// positive when they owe the user). Closes with the row when it is settled
/// with money (settle:with-money), else with null.
Future<ConsolidatedBalance?> showDebtSettleSheet(
  BuildContext context, {
  required Map<String, dynamic>? contact,
  required ConsolidatedBalance item,
}) =>
    showPoolatoSheet<ConsolidatedBalance>(
      context,
      mutedHandle: true,
      backgroundColor: context.palette.surfaceContainer,
      builder: (_) => DebtSettleSheet(contact: contact, item: item),
    );

class DebtSettleSheet extends ConsumerStatefulWidget {
  const DebtSettleSheet({super.key, required this.contact, required this.item});

  final Map<String, dynamic>? contact;
  final ConsolidatedBalance item;

  @override
  ConsumerState<DebtSettleSheet> createState() => _DebtSettleSheetState();
}

class _DebtSettleSheetState extends ConsumerState<DebtSettleSheet> {
  static final _amountPattern = RegExp(r'^(?!0\d)\d*\.?\d*$');

  String _method = 'with-money';
  late final TextEditingController _amount =
      TextEditingController(text: formatNumberWithCommas(jsNumberToString(_maxAmount)));
  bool _isSaving = false;
  bool _isSaveComplete = false;

  bool get _isClaim => widget.item.amount > 0;
  num get _maxAmount => widget.item.amount.abs();
  bool get _isWithoutMoney => _method == 'without-money';

  num get _amountValue {
    final n = jsNumber(removeCommas(_amount.text));
    return n.isNaN ? 0 : n;
  }

  bool get _isOverMax => _amountValue > _maxAmount;
  bool get _canSettle => _amountValue > 0 && !_isOverMax;

  List<({String key, String title, String hint})> get _options => [
        (
          key: 'with-money',
          title: _isClaim ? 'با دریافت پول' : 'با پرداخت پول',
          hint: 'با ثبت تراکنش انجام می‌شود',
        ),
        (
          key: 'without-money',
          title: 'بدون انتقال پول',
          hint: 'فقط از بدهی/طلب کسر می‌شود',
        ),
      ];

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  // a converted balance can have decimals, e.g. rials in toman
  void _validateNumberInput(String raw) {
    final value = persianToEnglishDigits(removeCommas(raw) ?? '');
    final next = _amountPattern.hasMatch(value) && value.length <= 15 ? formatNumberWithCommas(value) : _lastAmount;
    _lastAmount = next;
    if (_amount.text != next) {
      _amount.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: next.length));
    }
    setState(() {});
  }

  late String _lastAmount = _amount.text;

  // The opposite of the row: a claim is settled by a debt to the contact,
  // a debt by a claim from them, in the row's currency
  Future<void> _settleWithoutMoney() async {
    final contact = widget.contact;
    if (!_canSettle || contact == null) return;
    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(debtProvider.notifier).addDebt({
        'type': _isClaim ? 'debt' : 'claim',
        'amount': jsNumberToString(_amountValue),
        'due': getCurrentJalaaliDateTime(),
        'description': '',
        'contact': contact['id'],
        'currency': widget.item.currencyName,
        'isSettlement': true,
      });
      if (mounted) setState(() => _isSaveComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop();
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

  void _submit() {
    if (_method == 'with-money') {
      Navigator.of(context).pop(widget.item);
      return;
    }
    _settleWithoutMoney();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant);
    final contactName = jsTruthy(widget.contact?['name']) ? '${widget.contact!['name']}' : 'مخاطب';

    Widget option(({String key, String title, String hint}) o) {
      final checked = _method == o.key;
      return Semantics(
        inMutuallyExclusiveGroup: true,
        checked: checked,
        button: true,
        child: GestureDetector(
          key: ValueKey('settle-option-${o.key}'),
          onTap: () => setState(() => _method = o.key),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            constraints: const BoxConstraints(minHeight: 52),
            padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3.5)),
            decoration: BoxDecoration(
              color: checked ? p['success-container'] : Colors.transparent,
              border: Border.all(color: checked ? p.success : p['surface-outline-variant']),
              borderRadius: BorderRadius.circular(Radii.r3x),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(o.title,
                          style: PoolatoTypography.bodyMedium.copyWith(
                              color: p.onSurface, fontWeight: checked ? FontWeight.w700 : FontWeight.w500)),
                      Text(o.hint, style: label),
                    ],
                  ),
                ),
                if (checked) ...[
                  SizedBox(width: space(2.5)),
                  BaseIcon('tick', size: 20, color: p['on-success-container']),
                ],
              ],
            ),
          ),
        ),
      );
    }

    // scrolls when the keyboard leaves it less room
    return SingleChildScrollView(
      child: Container(
      color: p.surfaceContainer,
      padding: EdgeInsets.all(space(6)).copyWith(left: space(5), right: space(5)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('تسویه حساب با $contactName', style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
          SizedBox(height: space(3.5)),
          Padding(padding: EdgeInsets.symmetric(horizontal: space(1)), child: Text('چطور تسویه شد؟', style: label)),
          SizedBox(height: space(1.5)),
          for (final (i, o) in _options.indexed) ...[
            if (i > 0) SizedBox(height: space(2)),
            option(o),
          ],
          SizedBox(height: space(3.5)),
          // always takes its space, so the sheet keeps one height and only
          // the field fades in and out
          IgnorePointer(
            ignoring: !_isWithoutMoney,
            child: ExcludeSemantics(
              excluding: !_isWithoutMoney,
              child: AnimatedOpacity(
                opacity: _isWithoutMoney ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: AnimatedSlide(
                  offset: _isWithoutMoney ? Offset.zero : const Offset(0, -0.02),
                  duration: const Duration(milliseconds: 200),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                            padding: EdgeInsets.symmetric(horizontal: space(1)),
                            child: Text('مبلغ تسویه', style: label)),
                        SizedBox(height: space(1.5)),
                        Container(
                          height: 48,
                          padding: EdgeInsets.symmetric(horizontal: space(3.5)),
                          decoration: BoxDecoration(
                            border: Border.all(color: _isOverMax ? p.error : p['surface-outline-variant']),
                            borderRadius: BorderRadius.circular(Radii.r3x),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const ValueKey('settle-amount'),
                                  controller: _amount,
                                  enabled: _isWithoutMoney,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  onChanged: _validateNumberInput,
                                  style: PoolatoTypography.bodyMedium
                                      .copyWith(fontWeight: FontWeight.w500, color: p['input-text']),
                                  decoration: const InputDecoration(border: InputBorder.none, isCollapsed: true),
                                ),
                              ),
                              SizedBox(width: space(2.5)),
                              Text(widget.item.currencyName, style: label),
                            ],
                          ),
                        ),
                        SizedBox(height: space(1.5)),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: space(1)),
                          child: Text(
                            'حداکثر ${formatNumberWithCommas(jsNumberToString(_maxAmount))} ${widget.item.currencyName} · برای تسویهٔ بخشی، مبلغ را کم کنید',
                            style: TextStyle(
                                fontFamily: label.fontFamily,
                                fontSize: 11,
                                height: 16 / 11,
                                color: _isOverMax ? p.error : p.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          BaseButton(
            key: const ValueKey('settle-submit'),
            isBlock: true,
            isLoading: _isSaving,
            disabled: _method == 'without-money' && !_canSettle,
            loading: LoadingCircleTick(isLoadingComplete: _isSaveComplete),
            onPressed: _submit,
            child: Text(_isWithoutMoney ? 'تسویه حساب' : 'ثبت تراکنش'),
          ),
        ],
      ),
      ),
    );
  }
}
