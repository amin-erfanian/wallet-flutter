// Port of components/view-component/dashboard/widgets/due.vue: one day's
// events, with a day back / forward. As upstream, contacts' settlement dues
// aren't listed here (PROGRESS.md, Phase 11).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../theme/typography.dart';
import '../../../../utilities/jalaali_calculations.dart';
import '../../../../views/due/due_composable.dart';
import '../../../../views/due/due_day_heading.dart';
import '../../../../views/due/due_elements.dart';
import 'widget_card.dart';

class DueWidget extends ConsumerStatefulWidget {
  const DueWidget({super.key, this.onOpenActions});

  final ValueChanged<String>? onOpenActions;

  @override
  ConsumerState<DueWidget> createState() => _DueWidgetState();
}

class _DueWidgetState extends ConsumerState<DueWidget> {
  String _selectedDay = getCurrentJalaaliDateTime();

  @override
  Widget build(BuildContext context) {
    final groups = [
      for (final group in ref.watch(dueGroupsProvider))
        if (group.date == _selectedDay) group,
    ];
    return WidgetCard(
      widgetKey: 'due',
      title: 'رویدادها',
      routeLabel: 'مشاهده بیشتر..',
      routeName: 'due',
      onOpenActions: widget.onOpenActions,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DueDayHeading(
            day: _selectedDay,
            onChanged: (day) => setState(() => _selectedDay = day),
            padding: EdgeInsets.all(space(4)),
          ),
          Padding(
            padding: EdgeInsets.only(left: space(2)),
            child: groups.isEmpty
                ? const WidgetNoContent(icon: 'calendar', text: 'هیچ رویدادی برای این روز ندارید!')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: space(2),
                    children: [
                      for (final group in groups)
                        DueElements(
                          installments: group.installments,
                          notes: group.notes,
                          debts: group.debts,
                          checks: group.checks,
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
