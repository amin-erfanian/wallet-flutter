// Ports of components/view-component/reminder/reminders-field.vue and
// reminders-card.vue: an item's reminders listed in place (in the order they
// fire), each opening the reminders sheet to edit it, with an add button
// below while under the limit and the notifications-off alert above.
// [RemindersField] is a form's (saved with the form, through [onChanged]);
// [RemindersCard] is an item's own page's, saved as soon as they change.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../constants/reminder.dart';
import '../../../stores/reminder/reminder_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/reminder_limit_utilities.dart';
import '../../../utilities/reminder_utilities.dart';
import 'reminder_widgets.dart';
import 'reminders_sheet.dart';

class _RemindersList extends StatelessWidget {
  const _RemindersList({
    required this.title,
    required this.titleStyle,
    required this.reminders,
    required this.onChanged,
    this.subtitle = '',
    this.hint = '',
    this.dueNoun = 'سررسید',
    this.dueDate = '',
    this.allowDate = false,
    this.gap = 6,
    this.daily = false,
    this.otherCount = 0,
    this.max,
  });

  final int otherCount;
  final int? max;

  final double gap;
  final bool daily;
  final String title;
  final TextStyle titleStyle;
  final List<Map<String, dynamic>> reminders;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;
  final String subtitle;
  final String hint;
  final String dueNoun;
  final String dueDate;
  final bool allowDate;

  void _openSheet(BuildContext context, ReminderSheetStart start) => showRemindersSheet(
        context,
        reminders: reminders,
        onChanged: onChanged,
        start: start,
        subtitle: subtitle,
        dueNoun: dueNoun,
        dueDate: dueDate,
        allowDate: allowDate,
        daily: daily,
        max: max,
      );

  Future<void> _openAdd(BuildContext context) async {
    if (!await checkReminderLimit(reminders.length + otherCount) || !context.mounted) return;
    _openSheet(context, (step: 'add', id: null));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sorted = sortReminders(reminders, dueDate.isEmpty ? null : dueDate);
    final children = <Widget>[
      Text(title, style: titleStyle),
      if (reminders.isNotEmpty) const ReminderPermissionAlert(),
      for (final reminder in sorted)
        ReminderRow(
          key: ValueKey(reminder['id']),
          reminder: reminder,
          past: isReminderPast(dueDate.isEmpty ? null : dueDate, reminder),
          onOpen: () => _openSheet(context, (step: 'edit', id: reminder['id'])),
          onRemove: () => onChanged([for (final r in reminders) if (r['id'] != reminder['id']) r]),
        ),
      if (canAddReminder(reminders, isDaily: daily, max: max))
        ReminderAddButton(onPressed: () => _openAdd(context)),
      if (hint.isNotEmpty)
        Padding(
          padding: EdgeInsets.symmetric(horizontal: space(1)),
          child: Text(hint, style: PoolatoTypography.labelSmall.copyWith(color: p.onSurfaceVariant)),
        ),
    ];
    return Semantics(
      container: true,
      label: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: gap),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// A form's reminders, saved with the form.
class RemindersField extends StatelessWidget {
  const RemindersField({
    super.key,
    required this.reminders,
    required this.onChanged,
    this.subtitle = '',
    this.hint = '',
    this.dueNoun = 'سررسید',
    this.dueDate = '',
    this.allowDate = false,
    this.otherCount = 0,
  });

  final List<Map<String, dynamic>> reminders;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;
  final String subtitle;
  final String hint;
  final String dueNoun;
  final String dueDate;
  final bool allowDate;

  /// Reminders that count to the same free limit: those of the contact's
  /// other due dates.
  final int otherCount;

  @override
  Widget build(BuildContext context) => _RemindersList(
        title: 'یادآور',
        titleStyle: PoolatoTypography.bodySmall.copyWith(color: context.palette.onSurfaceVariant),
        reminders: reminders,
        onChanged: onChanged,
        subtitle: subtitle,
        hint: hint,
        dueNoun: dueNoun,
        dueDate: dueDate,
        allowDate: allowDate,
        otherCount: otherCount,
      );
}

/// An item's reminders on its own page, changed in place.
class RemindersCard extends ConsumerWidget {
  const RemindersCard({
    super.key,
    required this.target,
    this.title = 'یادآور',
    this.subtitle = '',
    this.hint = '',
    this.dueNoun = 'سررسید',
    this.dueDate = '',
    this.allowDate = false,
    this.titleStyle,
    this.max,
  });

  /// { type: 'loan', id }
  final Map<String, dynamic> target;
  final String title;
  final String subtitle;
  final String hint;
  final String dueNoun;
  final String dueDate;
  final bool allowDate;

  /// how many it can have, when not the usual number
  final int? max;

  /// the card's title style (.reminders-card__title, set by its page)
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminders = ref.watch(reminderProvider).remindersOf('${target['type']}', target['id']);
    final p = context.palette;
    return Container(
      padding: EdgeInsets.all(space(4)),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r4x)),
      child: _RemindersList(
      gap: space(2),
      daily: target['type'] == 'daily',
      title: title,
      titleStyle: titleStyle ?? PoolatoTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700, color: p.onSurface),
      reminders: reminders,
      // saved as soon as they change
      onChanged: (list) => ref.read(reminderProvider.notifier).setTargetReminders(target, list),
      subtitle: subtitle,
      hint: hint,
      dueNoun: dueNoun,
      dueDate: dueDate,
      allowDate: allowDate,
      max: max,
      ),
    );
  }
}

/// Port of daily-reminders-card.vue: the reminders to record the day's
/// transactions (settings, intro).
class DailyRemindersCard extends StatelessWidget {
  const DailyRemindersCard({super.key});

  @override
  Widget build(BuildContext context) => const RemindersCard(
        target: DAILY_TARGET,
        title: 'یادآوری روزانه ثبت تراکنش‌ها',
        subtitle: 'ثبت تراکنش‌های روز',
        hint: 'تا $MAX_DAILY_REMINDERS یادآور که هر روز سر ساعت خودشان تکرار می‌شوند.',
      );
}
