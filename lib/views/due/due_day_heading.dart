// The calendar heading due-view.vue and widgets/due.vue share: when the
// chosen day is, and a day back / forward.
import 'package:flutter/material.dart';

import '../../components/common/base/base_icon.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/get_formatted_date.dart';
import '../../utilities/jalaali_calculations.dart';

class DueDayHeading extends StatelessWidget {
  const DueDayHeading({super.key, required this.day, required this.onChanged, required this.padding});

  final String day;
  final ValueChanged<String> onChanged;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget step(String action, int quarterTurns) => GestureDetector(
          key: ValueKey('due-day-$action'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(getDay(day, action)),
          child: RotatedBox(
            quarterTurns: quarterTurns,
            child: BaseIcon('arrow-left', size: 24, color: p.textOnMain10),
          ),
        );
    return Padding(
      padding: padding,
      child: Row(
        children: [
          BaseIcon('calendar.outline', size: 24, color: p.textOnMain10),
          SizedBox(width: space(1)),
          Expanded(
            child: Text(getDateRange(day),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
          ),
          // a tap between the arrows doesn't toggle the calendar
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: space(4),
              children: [
                step('prev', 2),
                Text(formatJalaaliFullDate(day, showYear: false),
                    key: const ValueKey('due-day'),
                    softWrap: false,
                    style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30)),
                step('next', 0),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
