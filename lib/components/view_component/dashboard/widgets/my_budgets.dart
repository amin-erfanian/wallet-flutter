// Port of components/view-component/dashboard/widgets/my-budgets.vue: the
// budgets of the current budget month (the month that holds today, counted
// from the budget filter's start day), each with what it spent; tapping one
// shows its category's transactions.
// Vue quirks kept: the `size` prop limits nothing; the transactions shown
// are the category's own (not its sub categories').
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../libs/jalaali.dart' as jalaali;
import '../../../../stores/budget_filter/budget_filter_notifier.dart';
import '../../../../stores/budgets/budget_notifier.dart';
import '../../../../stores/category/category_notifier.dart';
import '../../../../stores/transaction/transaction_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/compare_jalaali_date_utilities.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/period_context_manager.dart';
import '../../../../views/budget/budget_view.dart' show budgetCategoryColor, budgetProgress, budgetSpendExpression;
import '../../../common/base/base_icon.dart';
import '../../../general/progress.dart';
import '../../../shared/titled_transaction_list.dart';
import 'widget_card.dart';

/// budgetPeriod: today's budget month for [startDayValue] (0 = the 1st).
DateRangeMap currentBudgetPeriod(int startDayValue, {DateTime? now}) {
  final today = jalaali.toJalaali(now ?? DateTime.now());
  var year = today.jy;
  var month = today.jm;
  if (today.jd < startDayValue + 1) {
    if (month == 1) {
      month = 12;
      year -= 1;
    } else {
      month -= 1;
    }
  }
  return getMonthlyDateRange(year, month, startDayValue);
}

class MyBudgetsWidget extends ConsumerWidget {
  const MyBudgetsWidget({super.key, this.onOpenActions});

  final ValueChanged<String>? onOpenActions;

  void _showCategoryTransactions(BuildContext context, WidgetRef ref, Map<String, dynamic> budget) {
    final category = budget['category'] as Map? ?? const {};
    final date = Map<String, dynamic>.from(budget['date'] as Map);
    final transactions = [
      for (final t in ref.read(transactionProvider.notifier).getTransactionsInRange(date, raw: false))
        if ((t['category'] as Map?)?['id'] == category['id']) t,
    ];
    Navigator.of(context).push(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 400),
      reverseTransitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (routeContext, _, _) => Material(
        child: TitledTransactionList(
          transactions: transactions,
          title: '${category['name']}',
          filter: '${date['from']} - ${date['to']}',
          onClose: () => Navigator.of(routeContext).pop(),
        ),
      ),
      transitionsBuilder: (_, animation, _, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero)
            .animate(CurvedAnimation(parent: animation, curve: const Cubic(0.54, 0.35, 0.29, 0.99))),
        child: child,
      ),
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final startDay = ref.watch(budgetFilterProvider.select((s) => s.periodType['startDay']));
    final period = currentBudgetPeriod(startDay is Map ? jsNumber(startDay['value']).toInt() : 0);
    final categoryMap = ref.watch(categoryProvider.select((s) => s.categoryMap));

    bool inside(Map<String, dynamic> budget) {
      final date = budget['date'] as Map?;
      if (!jsTruthy(date?['from']) || !jsTruthy(date?['to'])) return false;
      try {
        return compareJalaaliDates('${date!['from']}', '${period['from']}') >= 0 &&
            compareJalaaliDates('${date['to']}', '${period['to']}') <= 0;
      } catch (_) {
        return false;
      }
    }

    final budgets = [for (final b in ref.watch(populatedBudgetsProvider)) if (inside(b)) b];

    return WidgetCard(
      widgetKey: 'my-budgets',
      routeLabel: 'مشاهده بیشتر..',
      routeName: 'budget',
      onOpenActions: onOpenActions,
      titleWidget: Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'بودجه‌ها '),
          TextSpan(text: '(ماهانه)', style: TextStyle(fontSize: 12, letterSpacing: -0.8, color: p.textOnMain30)),
        ]),
        style: TextStyle(fontFamily: kFontFamily, fontSize: 16, color: p.textOnMain10),
      ),
      child: budgets.isEmpty
          ? const WidgetNoContent(icon: 'budget', text: 'بودجه‌ای ثبت نکردید!')
          : Column(
              children: [
                for (var i = 0; i < budgets.length; i++)
                  Container(
                    key: ValueKey('my-budget-${budgets[i]['id']}'),
                    decoration: BoxDecoration(
                      border: i < budgets.length - 1 ? Border(bottom: BorderSide(color: p.border10)) : null,
                    ),
                    child: Container(
                      padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _row(context, ref, p, budgets[i], categoryMap),
                          SizedBox(height: space(2)),
                          ProgressBar(colorChange: true, barHeight: 6, percentage: budgetProgress(budgets[i])),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, PoolatoColors p, Map<String, dynamic> budget, Map<String, Rec> categoryMap) {
    final category = budget['category'] as Map? ?? const {};
    return Row(
      children: [
        if (jsTruthy(category['icon'])) ...[
          GestureDetector(
            onTap: () => _showCategoryTransactions(context, ref, budget),
            child: Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon(budgetCategoryColor(category, categoryMap))),
              child: BaseIcon('${category['icon']}', size: 14, color: p.textOnMinor10),
            ),
          ),
          SizedBox(width: space(2)),
        ],
        Expanded(
          child: GestureDetector(
            onTap: () => _showCategoryTransactions(context, ref, budget),
            child: Text('${category['name'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: kFontFamily, fontSize: 14, color: p.textOnMain10)),
          ),
        ),
        SizedBox(width: space(2)),
        Flexible(
          child: Text(
            budgetSpendExpression(budget, ref.watch(mainCurrencyProvider)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.left,
            style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain40),
          ),
        ),
      ],
    );
  }
}
