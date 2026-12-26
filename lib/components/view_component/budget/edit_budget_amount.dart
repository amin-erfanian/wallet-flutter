// Port of components/view-component/budget/edit-budget-amount.vue (2.0): the
// add-budget page for an existing budget (limit, category and source; no
// note), then ثبت. A rial budget opens in toman while toman is the main
// currency (and back), and is saved so: one money in two units. A copy of
// the budget is edited, so leaving without saving changes nothing.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../composables/use_main_currency.dart';
import '../../../stores/budgets/budget_notifier.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';
import 'add_budget.dart';

Future<void> showEditBudgetAmount(BuildContext context, {required Map<String, dynamic> budget}) =>
    showBudgetPage<void>(context, (_) => EditBudgetAmount(budget: budget));

/// toMainUnitBudget: the budget with its amount and currency in the main one
/// of toman and rial (unchanged otherwise).
Map<String, dynamic> toMainUnitBudget(Map<String, dynamic> source, MainCurrency main) {
  final n = jsNumber(removeCommas('${source['amount'] ?? 0}'));
  final shown = main.toMainUnit(n.isNaN ? 0 : n, source['currency']);
  if (shown.currency == source['currency']) return source;
  final amount = shown.amount;
  return {
    ...source,
    'amount': formatNumberWithCommas(amount is num ? jsNumberToString(jsNum(amount)) : '$amount'),
    'currency': shown.currency,
  };
}

class EditBudgetAmount extends ConsumerStatefulWidget {
  const EditBudgetAmount({super.key, required this.budget});

  final Map<String, dynamic> budget;

  @override
  ConsumerState<EditBudgetAmount> createState() => _EditBudgetAmountState();
}

class _EditBudgetAmountState extends ConsumerState<EditBudgetAmount> {
  late Map<String, dynamic> _budget = toMainUnitBudget({...widget.budget}, ref.read(mainCurrencyProvider));
  bool _isLoading = false;
  bool _isLoadingComplete = false;

  Future<void> _saveBudget() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    final navigator = Navigator.of(context);
    final updateBudget = {..._budget}..remove('expanded');
    try {
      // the store's update keeps the flag as it was; the category may have
      // changed to or from all of them here
      await ref.read(budgetProvider.notifier).updateBudget({
        ...updateBudget,
        'isAllCategories': (updateBudget['category'] as Map?)?['id'] == 'all',
      });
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
    return BudgetFormPage(
      title: 'ویرایش سقف بودجه',
      budget: _budget,
      onChanged: (b) => setState(() => _budget = b),
      hint: 'سقف، دسته‌بندی و منبع بودجه را تغییر بده و روی ثبت بزن.',
      submitText: 'ثبت',
      isLoading: _isLoading,
      isLoadingComplete: _isLoadingComplete,
      onSubmit: _saveBudget,
      onClose: () => Navigator.of(context).pop(),
    );
  }
}
