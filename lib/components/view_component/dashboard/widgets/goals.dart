// Port of components/view-component/dashboard/widgets/goals.vue: every goal
// that isn't reached yet, in the goals page's order, with its progress; tapping one opens it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../composables/use_goal_savings.dart';
import '../../../../composables/use_main_currency.dart';
import '../../../../router/config/route_names.dart';
import '../../../../stores/goal/goal_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../views/tools/goals/goal_item.dart' show GoalProgressBar, formatGoalAmount;
import '../../../common/base/base_icon.dart';
import 'widget_card.dart';

class GoalsWidget extends ConsumerWidget {
  const GoalsWidget({super.key, this.onOpenActions});

  final ValueChanged<String>? onOpenActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final state = ref.watch(goalProvider);
    final activeGoals = state.unreachedGoals;
    // what each goal's entries hold, valued at today's prices
    final savings = ref.watch(goalSavingsProvider);
    return WidgetCard(
      widgetKey: 'goals',
      title: 'اهداف مالی',
      routeLabel: 'مشاهده بیشتر..',
      routeName: RouteNames.goals,
      onOpenActions: onOpenActions,
      child: activeGoals.isEmpty
          ? WidgetNoContent(
              icon: 'goal',
              text: state.reachedGoals.isEmpty ? 'هدف مالی ثبت نکردید!' : 'همه‌ی هدف‌هایتان محقق شده‌اند.')
          : Column(
              children: [
                for (var i = 0; i < activeGoals.length; i++)
                  _goal(context, p, activeGoals[i], savings, ref.watch(mainCurrencyProvider),
                      last: i == activeGoals.length - 1),
              ],
            ),
    );
  }

  Widget _goal(BuildContext context, PoolatoColors p, Map<String, dynamic> goal, GoalSavings savings, MainCurrency main,
      {required bool last}) {
    final color = p.icon('${goal['color']}');
    final progress = savings.goalProgress(goal);
    // a toman goal shows rial when rial is the main currency, and back
    final currency = '${main.mainUnitOf(goal['currency']) ?? ''}';
    return GestureDetector(
      key: ValueKey('dashboard-goal-${goal['id']}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => context.pushNamed(RouteNames.goalDetails, pathParameters: {'id': '${goal['id']}'}),
      child: Container(
        padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(1)),
        decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: p.border10))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.1)),
                  child: BaseIcon('${goal['icon']}', key: ValueKey(goal['icon']), size: 16, color: color),
                ),
                SizedBox(width: space(2)),
                Expanded(
                  child: Text(
                    '${goal['title'] ?? ''}',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: kFontFamily, fontSize: 14, color: p.textOnMain10),
                  ),
                ),
                SizedBox(width: space(2)),
                Text('$progress%', style: PoolatoTypography.bodySmall.copyWith(color: color)),
              ],
            ),
            SizedBox(height: space(2)),
            GoalProgressBar(progress: progress, color: color, height: 6),
            SizedBox(height: space(2)),
            DefaultTextStyle(
              style: PoolatoTypography.bodySmall,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${formatGoalAmount(savings.goalSavedAmount(goal), main, goal['currency'])} $currency',
                      softWrap: false, style: TextStyle(color: p.textOnMain20)),
                  SizedBox(width: space(2)),
                  Text('${formatGoalAmount(goal['targetAmount'], main, goal['currency'])} $currency',
                      softWrap: false, style: TextStyle(color: p.textOnMain40)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
