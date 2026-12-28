// Port of stores/reminder/{state,getters,actions}.js (Pinia store
// `reminder`): an item's reminders (loans, notes, checks, contacts' dues)
// and the daily ones ({ type: 'daily' }, to record the day's transactions),
// kept in the `reminders` IDB store and synced; deleted ones stay marked
// isDeleted so the deletion syncs. Every change reschedules the device's
// notifications (reminder-scheduler).
import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/reminder.dart';
import '../../index_db/loans.dart';
import '../../index_db/reminders.dart';
import '../../index_db/simple_stores.dart' show Rec;
import '../../libs/object_id.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../services/notification_service.dart';
import '../../services/reminder_scheduler.dart';
import '../../utilities/error_reporter.dart';
import '../../utilities/js_values.dart';
import '../../utilities/reminder_utilities.dart';
import '../user/user_notifier.dart';

export '../../index_db/simple_stores.dart' show Rec;

// the old global installment setting reminded 7, 3 and 1 day before
const List<int> _legacyInstallmentOffsets = [7, 3, 1];
// set by the versions that moved the installment setting before
const String _legacyMigrationKey = 'remindersMigratedFromInstallmentSetting';
// one id for the reminder made from the old daily setting, so devices that
// each had it on end up with one after a sync
const String _legacyDailyReminderId = '64a1170000000000000000d1';

// while the app stays open (Android), the schedule window moves ahead and
// claims are renewed this often; coming back to the app does it too
const Duration _rescheduleInterval = Duration(hours: 6);
Timer? _rescheduleTimer;

class ReminderState {
  const ReminderState({this.reminders = const [], this.isLoaded = false, this.permission = 'granted'});

  /// saved reminders, deleted ones left out
  final List<Rec> reminders;
  final bool isLoaded;

  /// the device's notification permission: granted, denied, prompt…
  final String permission;

  ReminderState copyWith({List<Rec>? reminders, bool? isLoaded, String? permission}) => ReminderState(
        reminders: reminders ?? this.reminders,
        isLoaded: isLoaded ?? this.isLoaded,
        permission: permission ?? this.permission,
      );

  /// An item's reminders, in the order they fire (remindersOf).
  List<Rec> remindersOf(String type, Object? id, [String? dueDate]) => sortReminders([
        for (final r in reminders)
          if ((r['target'] as Map?)?['type'] == type && (r['target'] as Map?)?['id'] == id) r,
      ], dueDate);

  bool get isPermissionDenied => permission == 'denied';
}

final reminderProvider = NotifierProvider<ReminderNotifier, ReminderState>(ReminderNotifier.new);

/// A reminder of a list being saved: { id, offsetDays, time, date? }.
typedef ReminderInput = Map<String, dynamic>;

Rec _plain(Rec r) => Map<String, dynamic>.from(jsonDecode(jsonEncode(r)) as Map);

class ReminderNotifier extends Notifier<ReminderState> {
  @override
  ReminderState build() => const ReminderState();

  Rec _newReminder(Map<String, dynamic> target, ReminderInput input, int now) => {
        'id': jsTruthy(input['id']) ? input['id'] : ObjectId().toHexString(),
        'user': ref.read(userProvider).get<String>('id'),
        'target': {'type': target['type'], 'id': target['id']},
        'offsetDays': input['offsetDays'],
        'time': input['time'],
        'date': jsTruthy(input['date']) ? input['date'] : null,
        // the server sends it until an Android device schedules it (see
        // reminder-scheduler)
        'deliveredBy': REMINDER_DELIVERY['SERVER'],
        'deliveredByDevice': null,
        'deliveredByAt': null,
        'createdAt': now,
        'lastModified': now,
        'isDeleted': false,
      };

  Future<void> loadReminders() async {
    final saved = await idbGetReminders();
    state = state.copyWith(reminders: [for (final r in saved) if (r['isDeleted'] != true) r], isLoaded: true);
  }

  /// On app load: reads the reminders, turns the old daily and installment
  /// settings into reminders once, and schedules them.
  Future<void> initialize() async {
    try {
      await loadReminders();
      await refreshPermission();
      await migrateLegacyInstallmentSetting();
      await migrateLegacyDailySetting();
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': '[ReminderStore] initializing failed'});
    }
    await rescheduleReminders();

    if (notificationService.isNative && _rescheduleTimer == null) {
      _rescheduleTimer = Timer.periodic(_rescheduleInterval, (_) => rescheduleReminders());
    }
  }

  /// Back in the app: the permission may have changed in the settings.
  Future<void> onAppResume() async {
    await refreshPermission();
    await rescheduleReminders();
  }

  Future<void> refreshPermission() async {
    if (!notificationService.isNative) return;
    final permission = await notificationService.getPermissionStatus();
    state = state.copyWith(permission: permission);
  }

  /// Shows the system prompt; true when notifications are allowed.
  Future<bool> requestPermission() async {
    final granted = await notificationService.requestPermissions();
    await refreshPermission();
    if (granted) unawaited(rescheduleReminders());
    return granted;
  }

  Future<bool> openNotificationSettings() => notificationService.openNotificationSettings();

  /// Saves an item's reminders as this list: { id, offsetDays, time } each,
  /// plus date for one on a day of its own. Reminders of the item missing
  /// from it are deleted; deleted and changed ones get a new lastModified
  /// for the sync.
  Future<void> setTargetReminders(Map<String, dynamic> target, List<ReminderInput> list) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final current = [
      for (final r in state.reminders)
        if ((r['target'] as Map?)?['type'] == target['type'] && (r['target'] as Map?)?['id'] == target['id']) r,
    ];
    final currentById = {for (final r in current) r['id']: r};
    final listIds = {for (final r in list) r['id']};

    final changes = <Rec>[];
    for (final item in list) {
      final existing = currentById[item['id']];
      if (existing == null) {
        changes.add(_newReminder(target, item, now));
      } else if (!isSameReminder(existing, item)) {
        changes.add({
          ...existing,
          'offsetDays': item['offsetDays'],
          'time': item['time'],
          'date': jsTruthy(item['date']) ? item['date'] : null,
          'lastModified': now,
        });
      }
    }
    for (final reminder in current) {
      if (!listIds.contains(reminder['id'])) {
        changes.add({...reminder, 'isDeleted': true, 'lastModified': now});
      }
    }

    if (changes.isEmpty) return;

    await idbPutReminders([for (final c in changes) _plain(c)]);

    final changedIds = {for (final r in changes) r['id']};
    state = state.copyWith(reminders: [
      for (final r in state.reminders)
        if (!changedIds.contains(r['id'])) r,
      for (final r in changes)
        if (r['isDeleted'] != true) r,
    ]);

    unawaited(rescheduleReminders());
  }

  /// Removes one reminder, from the list of all of them.
  Future<void> deleteReminder(Rec reminder) async {
    final target = Map<String, dynamic>.from(reminder['target'] as Map);
    await setTargetReminders(target, [
      for (final r in state.reminders)
        if ((r['target'] as Map?)?['type'] == target['type'] &&
            (r['target'] as Map?)?['id'] == target['id'] &&
            r['id'] != reminder['id'])
          r,
    ]);
  }

  /// The item was deleted: so are its reminders.
  Future<void> deleteTargetReminders(Map<String, dynamic> target) => setTargetReminders(target, const []);

  /// The old setting reminded of every installment at one time. Its users
  /// keep that: each loan with unpaid installments gets the same reminders
  /// as its own, once.
  Future<void> migrateLegacyInstallmentSetting() async {
    final legacy = _legacySetting('installment');
    if (legacy == null) return;

    if (!jsTruthy(localStorage.getItem(_legacyMigrationKey))) {
      final time = toTimeString(_legacyTime(legacy) ?? (hour: 9, minute: 0));
      final loans = await idbGetLoans();
      final withReminders = {for (final r in state.reminders) (r['target'] as Map?)?['id']};

      for (final loan in loans) {
        final paidCount = (loan['paidPayments'] as List?)?.length ?? 0;
        final isActive = paidCount < jsNumber(loan['totalPaymentsCount']);
        if (loan['isDeleted'] == true || !isActive || withReminders.contains(loan['id'])) continue;
        await setTargetReminders(
          {'type': 'loan', 'id': loan['id']},
          [for (final offsetDays in _legacyInstallmentOffsets) {'offsetDays': offsetDays, 'time': time}],
        );
      }
    }

    ref.read(userProvider.notifier).clearLegacyReminderSetting('installment');
  }

  /// The old daily setting becomes a daily reminder at its time, once.
  Future<void> migrateLegacyDailySetting() async {
    final legacy = _legacySetting('daily');
    if (legacy == null) return;

    if (state.remindersOf(DAILY_TARGET['type']!, DAILY_TARGET['id']).isEmpty) {
      final time = _legacyTime(legacy) ?? (hour: 19, minute: 0);
      await setTargetReminders(DAILY_TARGET, [
        {
          'id': _legacyDailyReminderId,
          'offsetDays': 0,
          // reminders are in 5-minute steps, the old setting wasn't
          'time': toTimeString((hour: time.hour, minute: time.minute ~/ 5 * 5)),
        },
      ]);
    }

    ref.read(userProvider.notifier).clearLegacyReminderSetting('daily');
  }

  // the old toggle [key], when it's on
  Map? _legacySetting(String key) {
    final settings = ref.read(userProvider).data['reminders'];
    final legacy = settings is Map ? settings[key] : null;
    return legacy is Map && legacy['enabled'] == true ? legacy : null;
  }

  ({int hour, int minute})? _legacyTime(Map legacy) {
    final time = legacy['time'];
    if (time is! Map) return null;
    int read(String key) => time[key] is num ? (time[key] as num).toInt() : 0;
    return (hour: read('hour'), minute: read('minute'));
  }
}
