// Port of views/tools/goals/goal-item.vue: a goal card (icon, title,
// deadline, progress badge, bar, saved / target). The icon, badge and bar
// take the goal's colour; the drag handle shows in custom order.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_icon.dart';
import '../../../composables/use_goal_savings.dart';
import '../../../composables/use_main_currency.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/goal_utilities.dart';
import '../../../utilities/js_values.dart';

/// formatNumberWithCommas(String(Math.round(Number(amount) || 0))); with
/// [main], a toman goal's amount shows in rial when rial is the main
/// currency, and back (toMainUnit(amount, [currency])).
String formatGoalAmount(Object? amount, [MainCurrency? main, Object? currency]) {
  final n = main == null ? jsNumber(amount) : main.mainUnitAmount(amount, currency);
  return formatNumberWithCommas('${jsRound(n.isNaN ? 0 : n).toInt()}');
}

class GoalItem extends ConsumerWidget {
  const GoalItem({super.key, required this.goal, this.showDragHandle = false, this.dragHandle, this.onTap});

  final Map<String, dynamic> goal;

  /// the handle the goals page drags the goal by, in custom order
  final bool showDragHandle;

  /// wraps the handle icon (ReorderableDragStartListener)
  final Widget Function(Widget handle)? dragHandle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    // what the goal's entries hold, valued at today's prices
    final savings = ref.watch(goalSavingsProvider);
    final savedAmount = savings.goalSavedAmount(goal);
    final progress = savings.goalProgress(goal);
    // a toman goal shows rial when rial is the main currency, and back
    final main = ref.watch(mainCurrencyProvider);
    final shownCurrency = '${main.mainUnitOf(goal['currency']) ?? ''}';
    // a reached goal is grayed out
    final color = goal['isReached'] == true ? p.onSurfaceVariantLow : p.icon('${goal['color']}');
    // the goal's color at a tenth, for the icon and badge backgrounds
    final tint = color.withValues(alpha: 0.1);
    const duration = Duration(milliseconds: 250);

    final handleIcon = BaseIcon('drag', size: 22, color: p.textOnMain30);

    return GestureDetector(
      key: ValueKey('goal-${goal['id']}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(space(4)),
        decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r3x)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                // collapsed, with the gap cancelled, so showing/hiding it
                // slides the content instead of jumping
                AnimatedContainer(
                  duration: duration,
                  curve: Curves.ease,
                  width: showDragHandle ? 22 + space(2) : 0,
                  child: AnimatedOpacity(
                    duration: duration,
                    opacity: showDragHandle ? 1 : 0,
                    child: UnconstrainedBox(
                      constrainedAxis: Axis.vertical,
                      alignment: AlignmentDirectional.centerStart,
                      clipBehavior: Clip.hardEdge,
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(end: space(2)),
                        child: dragHandle != null && showDragHandle ? dragHandle!(handleIcon) : handleIcon,
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: tint),
                  child: BaseIcon('${goal['icon']}', key: ValueKey(goal['icon']), size: 24, color: color),
                ),
                SizedBox(width: space(2)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${goal['title'] ?? ''}',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface),
                      ),
                      SizedBox(height: space(1)),
                      Text(
                        goal['isReached'] == true ? 'محقق شده' : formatGoalDeadline(goal['date'] as String?),
                        style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: space(2)),
                Container(
                  constraints: const BoxConstraints(minWidth: 48),
                  height: 28,
                  padding: EdgeInsets.symmetric(horizontal: space(2)),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(Radii.r2x)),
                  child: Text('$progress%', style: PoolatoTypography.vLabelSmall.copyWith(color: color)),
                ),
              ],
            ),
            SizedBox(height: space(4)),
            Semantics(
              value: '$progress%',
              child: GoalProgressBar(progress: progress, color: color),
            ),
            SizedBox(height: space(1)),
            DefaultTextStyle(
              style: PoolatoTypography.vBodySmall,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${formatGoalAmount(savedAmount, main, goal['currency'])} $shownCurrency',
                      softWrap: false, style: TextStyle(color: p.onSurface)),
                  SizedBox(width: space(2)),
                  Text('${formatGoalAmount(goal['targetAmount'], main, goal['currency'])} $shownCurrency',
                      softWrap: false, style: TextStyle(color: p.onSurfaceVariantLow)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// .goal__track / .goal__fill: an 8px track; RTL, the fill grows from the
/// right (width transition 0.3s ease).
class GoalProgressBar extends StatelessWidget {
  const GoalProgressBar({super.key, required this.progress, required this.color, this.height = 8});

  final int progress;
  final Color color;

  /// 8px on the goal cards, 6px in the dashboard widget
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: height,
        color: p['surface-outline-variant'],
        alignment: AlignmentDirectional.centerStart,
        child: AnimatedFractionallySizedBox(
          duration: const Duration(milliseconds: 300),
          curve: Curves.ease,
          widthFactor: progress.clamp(0, 100) / 100,
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ),
    );
  }
}
