// Port of components/view-component/budget/add-budget.vue (95% sheet): the
// amount (a hidden input over the big number: a tap clears it; digits only,
// no leading zero, at most 12) in the wallets' first currency, the category
// (expense, or every expense), the source (a currency's transactions) and a
// note. [BudgetAmountHeader] is shared with edit-budget-amount.vue.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../stores/budgets/budget_notifier.dart';
import '../../../stores/resource/resource_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';
import '../../../utilities/persian_to_english_digits_utilities.dart';
import '../../common/base/base_bottom_sheet.dart';
import '../../common/base/base_button.dart';
import '../../common/base/base_icon.dart';
import '../../common/base/base_text_input.dart';
import '../../general/loading_circle_tick.dart';
import '../add_transaction/category_selection.dart';
import '../add_transaction/multi_resource_selection.dart';

const Color _white = Color(0xFFFAFAFA);

/// validateNumberInput: digits only (Persian ones too), no leading zero, at
/// most 12; null when refused.
String? acceptBudgetAmount(String raw) {
  final value = persianToEnglishDigits(removeCommas(raw) ?? '');
  if (!RegExp(r'^(?!0)[0-9]*$').hasMatch(value) || value.length > 12) return null;
  return formatNumberWithCommas(value);
}

/// "همه‌ی تراکنش‌های تومانی" (budgetResources).
String budgetResourcesText(Object? currency) => jsTruthy(currency) ? 'همه‌ی تراکنش‌های $currencyی' : '';

/// The primary header of the budget sheets: the title, the close icon, the
/// amount over a hidden input and the currency.
class BudgetAmountHeader extends StatefulWidget {
  const BudgetAmountHeader({
    super.key,
    required this.title,
    required this.amount,
    required this.currency,
    required this.onAmount,
    required this.onClose,
  });

  final String title;
  final String amount;
  final Object? currency;
  final ValueChanged<String> onAmount;
  final VoidCallback onClose;

  @override
  State<BudgetAmountHeader> createState() => _BudgetAmountHeaderState();
}

class _BudgetAmountHeaderState extends State<BudgetAmountHeader> {
  late final TextEditingController _controller = TextEditingController(text: widget.amount);

  @override
  void didUpdateWidget(BudgetAmountHeader old) {
    super.didUpdateWidget(old);
    // a refused value is put back: the input shows the model
    if (_controller.text != widget.amount) {
      _controller.value = TextEditingValue(
        text: widget.amount,
        selection: TextSelection.collapsed(offset: widget.amount.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _input(String raw) {
    final accepted = acceptBudgetAmount(raw);
    widget.onAmount(accepted ?? widget.amount);
    if (accepted == null) {
      _controller.value = TextEditingValue(
        text: widget.amount,
        selection: TextSelection.collapsed(offset: widget.amount.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      color: p.primary,
      padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(6)),
      child: Column(
        children: [
          // the close icon sits on the left (absolute in the Vue sheet)
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.all(space(2)),
                  child: Text(widget.title, style: PoolatoTypography.titleSmall.copyWith(color: _white)),
                ),
              ),
              Semantics(
                button: true,
                label: 'بستن',
                child: GestureDetector(
                  key: const ValueKey('budget-close'),
                  onTap: widget.onClose,
                  child: const BaseIcon('close-circle', size: 26, color: _white),
                ),
              ),
            ],
          ),
          SizedBox(height: space(4)),
          Padding(
            padding: EdgeInsets.fromLTRB(space(2), space(5), space(2), space(6)),
            child: Row(
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 64),
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: space(2)),
                      child: Stack(
                        alignment: AlignmentDirectional.centerStart,
                        children: [
                          Text(
                            widget.amount.isEmpty ? '0' : widget.amount,
                            style: const TextStyle(fontFamily: kFontFamily, fontSize: 34, letterSpacing: 2, color: _white),
                          ),
                          // the hidden input over the number; a tap clears the amount
                          Positioned.fill(
                            child: Opacity(
                              opacity: 0,
                              child: TextField(
                                key: const ValueKey('budget-amount'),
                                controller: _controller,
                                autofocus: true,
                                onTap: () => widget.onAmount(''),
                                onChanged: _input,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                inputFormatters: [LengthLimitingTextInputFormatter(20)],
                                showCursor: false,
                                style: const TextStyle(fontSize: 34, letterSpacing: 4),
                                decoration: const InputDecoration(border: InputBorder.none, isCollapsed: true),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
                  decoration: BoxDecoration(color: const Color(0x33F0F8FF), borderRadius: BorderRadius.circular(Radii.r3x)),
                  child: Text('${widget.currency ?? ''}',
                      style: const TextStyle(fontFamily: kFontFamily, fontSize: 18, color: _white)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A row of the budget sheets (.add-budget__content li).
class BudgetSheetRow extends StatelessWidget {
  const BudgetSheetRow({super.key, required this.label, required this.child, this.onTap});

  final String label;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(space(5)),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border10))),
        child: Row(
          children: [
            Text(label, style: TextStyle(fontFamily: kFontFamily, color: p.textOnMain10)),
            SizedBox(width: space(4)),
            Expanded(
              child: DefaultTextStyle.merge(style: PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain10), child: child),
            ),
          ],
        ),
      ),
    );
  }
}

/// [period]: the budget filter's dates.
Future<void> showAddBudget(BuildContext context, {required Map<String, dynamic> period}) => showPoolatoSheet<void>(
      context,
      size: const SheetSize.percent(95),
      builder: (_) => AddBudget(period: period),
    );

class AddBudget extends ConsumerStatefulWidget {
  const AddBudget({super.key, required this.period});

  final Map<String, dynamic> period;

  @override
  ConsumerState<AddBudget> createState() => _AddBudgetState();
}

class _AddBudgetState extends ConsumerState<AddBudget> {
  late Map<String, dynamic> _budget = {
    'category': null,
    'type': 'expense',
    'amount': '',
    'date': null,
    'currency': _firstCurrency(),
    'description': '',
    'resourceType': 'currency',
  };

  bool _isLoading = false;
  bool _isLoadingComplete = false;

  Object? _firstCurrency() {
    final groups = ref.read(currencyGroupsProvider);
    return groups.isEmpty ? null : groups.first.currency;
  }

  void _set(String key, Object? value) => setState(() => _budget = {..._budget, key: value});

  Future<void> _pickCategory() async {
    final picked = await showCategorySelection(context, categoryType: 'expense', hasBack: true, hasAllSelect: true);
    if (picked != null) _set('category', picked);
  }

  Future<void> _pickSource() async {
    final currency = await showMultiResourceSelection(context, currency: _budget['currency'] as String?);
    if (currency != null) _set('currency', currency);
  }

  Future<void> _saveBudget() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(budgetProvider.notifier).addBudget({..._budget, 'date': widget.period});
      if (mounted) setState(() => _isLoadingComplete = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      navigator.pop();
    } catch (error) {
      debugPrint('$error');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLoadingComplete = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // the first currency once the wallets are there (not during a build)
    ref.listen(currencyGroupsProvider.select((g) => g.length), (_, length) {
      if (length == 0) return;
      Future.microtask(() {
        if (mounted) _set('currency', ref.read(currencyGroupsProvider).first.currency);
      });
    });
    return Column(
      children: [
        BudgetAmountHeader(
          title: 'افزودن بودجه',
          amount: '${_budget['amount']}',
          currency: _budget['currency'],
          onAmount: (v) => _set('amount', v),
          onClose: () => Navigator.of(context).pop(),
        ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  children: [
                    BudgetSheetRow(
                      key: const ValueKey('budget-category'),
                      label: 'دسته‌بندی:',
                      onTap: _pickCategory,
                      child: Text('${(_budget['category'] as Map?)?['name'] ?? ''}'),
                    ),
                    BudgetSheetRow(
                      key: const ValueKey('budget-source'),
                      label: 'منبع بودجه:',
                      onTap: _pickSource,
                      child: Text(budgetResourcesText(_budget['currency'])),
                    ),
                    BudgetSheetRow(
                      label: 'یادداشت:',
                      child: BaseTextInput(
                        value: '${_budget['description'] ?? ''}',
                        onChanged: (v) => _set('description', v),
                        placeholder: 'یادداشت را وارد نمایید',
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: EdgeInsets.fromLTRB(space(6), space(2), space(6), space(8)),
                      child: BaseButton(
                        key: const ValueKey('budget-submit'),
                        isBlock: true,
                        isLoading: _isLoading,
                        loading: LoadingCircleTick(isLoadingComplete: _isLoadingComplete),
                        onPressed: _saveBudget,
                        child: const Text('ثبت بودجه'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
