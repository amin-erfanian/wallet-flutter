// Port of views/intro/reminder.vue: the intro's reminder step. The daily
// "record today's transactions" reminder with its time picker (opened under
// the toggle); turning it on asks for the notification permission. The
// installment toggle is the PWA's (server push) and isn't shown in the app:
// the app sets reminders on each loan instead.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_expansion.dart';
import '../../components/common/base/base_toggle.dart';
import '../../components/common/time_picker.dart';
import '../../stores/user/user_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/error_reporter.dart';
import '../tools/settings/settings.dart' show SettingsHooks;
import 'intro_view.dart';

class IntroReminder extends ConsumerStatefulWidget {
  const IntroReminder({super.key, required this.onNext, required this.onBack});
  final VoidCallback onNext;
  final VoidCallback onBack;

  @override
  ConsumerState<IntroReminder> createState() => _IntroReminderState();
}

class _IntroReminderState extends ConsumerState<IntroReminder> {
  late bool _dailyEnabled = _daily()['enabled'] == true;
  late TimeOfDayValue _dailyTime = _readTime();
  Timer? _dailyTimeDebounce;

  Map _daily() {
    final reminders = ref.read(userProvider).data['reminders'];
    return reminders is Map && reminders['daily'] is Map ? reminders['daily'] as Map : const {};
  }

  TimeOfDayValue _readTime() {
    final time = _daily()['time'];
    int read(String key) => time is Map && time[key] is num ? (time[key] as num).toInt() : 0;
    return (hour: read('hour'), minute: read('minute'));
  }

  @override
  void dispose() {
    _dailyTimeDebounce?.cancel();
    super.dispose();
  }

  Future<void> _handleDailyNotificationToggle(bool enabled) async {
    setState(() => _dailyEnabled = enabled);
    final notifier = ref.read(userProvider.notifier);
    try {
      final hook = SettingsHooks.toggleReminder;
      final ok = hook == null ? enabled : await hook('daily', enabled);
      if (!mounted) return;
      if (enabled && ok) {
        notifier.setDailyReminder(true, {'hour': _dailyTime.hour, 'minute': _dailyTime.minute});
      } else {
        setState(() => _dailyEnabled = false);
        notifier.setDailyReminder(false);
      }
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Failed to toggle daily notification'});
      if (mounted) setState(() => _dailyEnabled = false);
      notifier.setDailyReminder(false);
    }
  }

  void _setDailyTime(TimeOfDayValue time) {
    setState(() => _dailyTime = time);
    ref.read(userProvider.notifier).setDailyReminderTime({'hour': time.hour, 'minute': time.minute});
    // If notification is enabled, reschedule with new time (debounced)
    if (!_dailyEnabled) return;
    _dailyTimeDebounce?.cancel();
    _dailyTimeDebounce = Timer(const Duration(milliseconds: 500), () {
      SettingsHooks.rescheduleDaily?.call(time.hour, time.minute);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final itemStyle = PoolatoTypography.titleSmall.copyWith(color: p.textOnMain20);
    return IntroStepScaffold(
      heading: 'تنظیم یادآور',
      actions: [
        BaseButton(isBlock: true, backgroundColor: p.secondary, onPressed: widget.onBack, child: const Text('قبلی')),
        BaseButton(isBlock: true, onPressed: widget.onNext, child: const Text('بعدی')),
      ],
      body: Padding(
        padding: EdgeInsets.only(top: space(4)),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(5)),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
          child: BaseExpansion(
            expanded: _dailyEnabled,
            defaultExpansion: false,
            onChanged: (_) {},
            header: Row(
              children: [
                Expanded(child: Text('یادآوری روزانه ثبت تراکنش‌ها', style: itemStyle)),
                SizedBox(width: space(6)),
                BaseToggle(
                  key: const ValueKey('intro-daily-reminder'),
                  checked: _dailyEnabled,
                  onChanged: _handleDailyNotificationToggle,
                ),
              ],
            ),
            contentBelow: Padding(
              padding: EdgeInsets.only(top: space(6)),
              child: Row(
                children: [
                  Expanded(
                    child: Text('زمان یادآوری:', style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain10)),
                  ),
                  SizedBox(width: space(6)),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: space(4)),
                    decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(space(2))),
                    child: TimePicker(value: _dailyTime, height: 108, onChanged: _setDailyTime),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
