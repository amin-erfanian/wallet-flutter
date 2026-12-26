// Port of views/budget/budget-detail.vue (2.0): a budget's own page (route
// budget-detail, /budget/:id). The header with the category's icon, a summary
// like the loans one (what's spent of the limit, a ring, the remaining or the
// overspent amount, the number of transactions), then the transactions its
// spent amount is made of, by day; tapping one opens it for editing.
// Spent and limit are shown in the main unit when the budget is in the other
// one of toman and rial (each transaction first in the budget's).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_icon.dart';
import '../../components/common/base/base_return_header.dart';
import '../../components/shared/titled_transaction_list.dart';
import '../../composables/use_main_currency.dart';
import '../../router/config/route_names.dart';
import '../../stores/budgets/budget_notifier.dart';
import '../../stores/transaction/transaction_notifier.dart';
import '../../theme/palette_tokens.dart' show iconColors;
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/get_formatted_date.dart';
import '../../utilities/js_values.dart';

class BudgetDetailView extends ConsumerStatefulWidget {
  const BudgetDetailView({super.key, required this.budgetId});

  final String budgetId;

  @override
  ConsumerState<BudgetDetailView> createState() => _BudgetDetailViewState();
}

class _BudgetDetailViewState extends ConsumerState<BudgetDetailView> {
  @override
  void initState() {
    super.initState();
    // opened straight from a link, the budgets may not be loaded yet
    Future.microtask(() {
      if (mounted && ref.read(budgetProvider).budgets.isEmpty) {
        ref.read(budgetProvider.notifier).getBudgets().catchError((_) {});
      }
    });
  }

  void _goBack() {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.goNamed(RouteNames.budget);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Rec? budget;
    for (final b in ref.watch(budgetProvider).budgets) {
      if ('${b['id']}' == widget.budgetId && b['isDeleted'] != true) budget = b;
    }
    final main = ref.watch(mainCurrencyProvider);
    final transactionList = ref.watch(transactionProvider.select((s) => s.transactionList));

    // the same transactions its spent amount is made of
    final transactions = budget == null ? <Rec>[] : budgetTransactionsOf(budget, transactionList);

    final category = budget?['category'] as Map?;
    final isAllCategories = category?['id'] == 'all';
    final categoryName = jsTruthy(category?['name']) ? '${category!['name']}' : 'بودجه';
    final categoryIcon = isAllCategories ? 'category' : (jsTruthy(category?['icon']) ? '${category!['icon']}' : 'category');
    // var(--icon-color-<color>, var(--palette-primary))
    final colorName = category?['color'];
    final categoryColor =
        jsTruthy(colorName) && (iconColors.containsKey(colorName) || colorName == 'bank') ? p.icon('$colorName') : p.primary;

    // "۱ دی تا ۳۰ دی"
    String periodText() {
      final date = budget?['date'] as Map?;
      final from = date?['from'];
      final to = date?['to'];
      if (!jsTruthy(from) || !jsTruthy(to)) return '';
      return '${formatJalaaliFullDate('$from', showDayName: false, showYear: false)} تا '
          '${formatJalaaliFullDate('$to', showDayName: false, showYear: false)}';
    }

    final period = periodText();

    return TitledTransactionList(
      key: ValueKey('budget-detail-${widget.budgetId}'),
      title: categoryName,
      filter: period,
      transactions: transactions,
      onClose: _goBack,
      backgroundColor: p.surface,
      contentPadding: EdgeInsets.fromLTRB(space(4), space(2), space(4), space(6)),
      header: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kMaxWidth),
          child: Padding(
            padding: EdgeInsets.only(bottom: space(2)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BaseReturnHeader(
                  title: categoryName,
                  onReturn: _goBack,
                  titleStart: budget == null
                      ? null
                      : Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: categoryColor.withValues(alpha: 0.14),
                          ),
                          child: BaseIcon(categoryIcon, size: 20, color: categoryColor),
                        ),
                ),
                if (budget != null)
                  _summary(p, budget, main, transactions, period)
                else
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: space(10), horizontal: space(4)),
                    child: Text(
                      'این بودجه پیدا نشد.',
                      textAlign: TextAlign.center,
                      style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // like the loans summary: what's spent of the limit, and a ring
  Widget _summary(PoolatoColors p, Rec budget, MainCurrency main, List<Rec> transactions, String period) {
    num inMain(num amount) => main.mainUnitAmount(amount, budget['currency']);
    final shownCurrency = '${main.mainUnitOf(budget['currency']) ?? ''}';
    final spent = inMain(transactions.fold<num>(0, (sum, t) => sum + budgetTransactionAmount(t, budget, main)));
    final rawLimit = jsNumber(removeCommas('${budget['amount'] ?? 0}'));
    final limit = inMain(rawLimit.isNaN ? 0 : rawLimit);
    final percent = jsTruthy(limit) ? jsRound(spent / limit * 100).toInt() : 0;
    final isOver = spent > limit;
    final onContainer = p['on-primary-container'];
    final caption = PoolatoTypography.bodySmall.copyWith(color: onContainer);

    Widget tile(String label, String value, {bool over = false, required String key}) => Expanded(
          child: Container(
            padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(2.5)),
            decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(3))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant)),
                Text(value,
                    key: ValueKey(key),
                    style: PoolatoTypography.vTitleSmall.copyWith(color: over ? p.error : p.onSurface)),
              ],
            ),
          ),
        );

    return Container(
      margin: EdgeInsets.symmetric(horizontal: space(4)),
      padding: EdgeInsets.all(space(4)),
      decoration: BoxDecoration(color: p['primary-container'], borderRadius: BorderRadius.circular(space(4))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('خرج‌شده', style: caption),
                    SizedBox(height: space(0.5)),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: formatNumberWithCommas(jsNum(spent))),
                        TextSpan(
                          text: ' $shownCurrency',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                      ]),
                      key: const ValueKey('budget-detail-spent'),
                      style: TextStyle(
                        fontFamily: kFontFamily,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        height: 32 / 22,
                        color: p.onSurface,
                      ),
                    ),
                    SizedBox(height: space(0.5)),
                    Text('از سقف ${formatNumberWithCommas(jsNum(limit))} $shownCurrency · $period', style: caption),
                  ],
                ),
              ),
              SizedBox(width: space(4)),
              Semantics(
                image: true,
                label: '$percent درصد از بودجه خرج شده',
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: CustomPaint(
                    painter: _RingPainter(
                      fraction: math.min(percent, 100) / 100,
                      color: isOver ? p.error : p.success,
                      track: p.surfaceContainer,
                    ),
                    child: Center(
                      child: Container(
                        width: 56,
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: p['primary-container']),
                        child: Text(
                          '$percent٪',
                          key: const ValueKey('budget-detail-percent'),
                          style: TextStyle(
                            fontFamily: kFontFamily,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 20 / 15,
                            color: p.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: space(3.5)),
          Row(
            children: [
              tile(
                isOver ? 'بیش از بودجه' : 'باقی‌مانده',
                formatNumberWithCommas(jsNum((limit - spent).abs())),
                over: isOver,
                key: 'budget-detail-remaining',
              ),
              SizedBox(width: space(2)),
              tile('تعداد تراکنش', '${transactions.length}', key: 'budget-detail-count'),
            ],
          ),
        ],
      ),
    );
  }
}

/// conic-gradient(color 0 percent, track percent 100%): a filled pie from the
/// top, clockwise, under the ring's inner circle.
class _RingPainter extends CustomPainter {
  const _RingPainter({required this.fraction, required this.color, required this.track});
  final double fraction;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawOval(rect, Paint()..color = track);
    if (fraction > 0) {
      canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * fraction, true, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction || old.color != color || old.track != track;
}
