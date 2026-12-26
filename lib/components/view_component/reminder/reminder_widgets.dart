// Ports of components/view-component/reminder/reminder-row.vue,
// reminder-add-button.vue and reminder-permission-alert.vue: one reminder of
// a list (open to edit, × to remove, greyed out once a one-time item's
// reminder fired), the "افزودن یادآور" button, and the alert shown while
// notifications are off (turn them on, or go to the settings once denied).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../stores/reminder/reminder_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/reminder_utilities.dart';
import '../../common/base/base_icon.dart';

class ReminderRow extends StatelessWidget {
  const ReminderRow({super.key, required this.reminder, this.past = false, required this.onOpen, required this.onRemove});

  final Map<String, dynamic> reminder;

  /// a one-time item's reminder that already fired
  final bool past;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = getReminderLabel(reminder);
    final color = past ? p.onSurfaceVariant : p.onSurface;
    return Container(
      height: 48,
      padding: EdgeInsetsDirectional.only(start: space(3.5)),
      decoration: BoxDecoration(
        // already fired: greyed out, still editable
        color: past ? p.surfaceContainerHigh : p.surface,
        borderRadius: BorderRadius.circular(Radii.r3x),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              key: ValueKey('reminder-row-${reminder['id']}'),
              behavior: HitTestBehavior.opaque,
              onTap: onOpen,
              child: Row(
                children: [
                  BaseIcon('notification.outline', size: 20, color: color),
                  SizedBox(width: space(2.5)),
                  Text(label, style: PoolatoTypography.bodyMedium.copyWith(color: color)),
                  if (past) ...[
                    const Spacer(),
                    Container(
                      padding: EdgeInsets.symmetric(vertical: 2, horizontal: space(2)),
                      decoration: BoxDecoration(
                          color: p['surface-outline-variant'], borderRadius: BorderRadius.circular(Radii.pill)),
                      child: Text('گذشته', style: PoolatoTypography.labelSmall.copyWith(color: p.onSurfaceVariant)),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Semantics(
            button: true,
            label: 'حذف یادآور $label',
            child: GestureDetector(
              key: ValueKey('reminder-remove-${reminder['id']}'),
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: SizedBox(
                width: 44,
                height: 48,
                child: Center(child: BaseIcon('close', size: 16, color: p.onSurfaceVariant)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ReminderAddButton extends StatelessWidget {
  const ReminderAddButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: GestureDetector(
        key: const ValueKey('reminder-add'),
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: SizedBox(
          height: 44,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: space(1)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration:
                      BoxDecoration(color: p.surfaceContainerHigh, borderRadius: BorderRadius.circular(Radii.r2x)),
                  child: BaseIcon('add', size: 16, color: p.onSurface),
                ),
                SizedBox(width: space(2.5)),
                Text('افزودن یادآور',
                    style: PoolatoTypography.bodySmall.copyWith(fontWeight: FontWeight.w500, color: p.onSurfaceVariant)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Notifications are off: the reminders are saved but never shown.
class ReminderPermissionAlert extends ConsumerWidget {
  const ReminderPermissionAlert({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final permission = ref.watch(reminderProvider.select((s) => s.permission));
    if (permission == 'granted') return const SizedBox.shrink();
    // once denied, Android shows no prompt: only its settings can allow it
    final isDenied = permission == 'denied';
    final store = ref.read(reminderProvider.notifier);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: EdgeInsets.all(space(3)),
        decoration: BoxDecoration(
          color: p['error-shade'],
          borderRadius: BorderRadius.circular(Radii.r3x),
          border: Border.all(color: p.error.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BaseIcon('info-circle.outline', size: 20, color: p.error),
                SizedBox(width: space(2)),
                Expanded(
                  child: Text('اعلان‌های پولاتو خاموش است و این یادآورها به شما نمی‌رسند.',
                      style: PoolatoTypography.bodySmall.copyWith(height: 20 / 12, color: p.error)),
                ),
              ],
            ),
            SizedBox(height: space(2.5)),
            GestureDetector(
              key: const ValueKey('reminder-permission-turn-on'),
              onTap: () => isDenied ? store.openNotificationSettings() : store.requestPermission(),
              child: Container(
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.surfaceContainer,
                  borderRadius: BorderRadius.circular(Radii.r3x),
                  border: Border.all(color: p['surface-outline-variant']),
                ),
                child: Text(isDenied ? 'رفتن به تنظیمات' : 'روشن کردن اعلان‌ها',
                    style: PoolatoTypography.bodySmall.copyWith(fontWeight: FontWeight.w700, color: p.onSurface)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
