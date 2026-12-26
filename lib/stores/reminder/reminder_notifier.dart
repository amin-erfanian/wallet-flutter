// Port of stores/reminder/{state,getters,actions}.js (Pinia store
// `reminder`): an item's reminders (loans, notes, checks, contacts' dues),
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
const String _legacyMigrationKey = 'remindersMigratedFromInstallmentSetting';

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

  /// On app load: reads the reminders, turns the old installment setting
  /// into reminders once, and schedules them.
  Future<void> initialize() async {
    try {
      await loadReminders();
      await refreshPermission();
      await migrateLegacyInstallmentSetting();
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

  /// The item was deleted: so are its reminders.
  Future<void> deleteTargetReminders(Map<String, dynamic> target) => setTargetReminders(target, const []);

  /// The old setting reminded of every installment at one time. Its users
  /// keep that: each loan with unpaid installments gets the same reminders
  /// as its own, once.
  Future<void> migrateLegacyInstallmentSetting() async {
    if (jsTruthy(localStorage.getItem(_legacyMigrationKey))) return;

    final userReminders = ref.read(userProvider).data['reminders'];
    final legacy = userReminders is Map ? userReminders['installment'] : null;

    if (notificationService.isNative && legacy is Map && legacy['enabled'] == true) {
      final legacyTime = legacy['time'];
      final time = toTimeString(legacyTime is Map
          ? (hour: (legacyTime['hour'] as num?)?.toInt() ?? 0, minute: (legacyTime['minute'] as num?)?.toInt() ?? 0)
          : (hour: 9, minute: 0));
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

    localStorage.setItem(_legacyMigrationKey, 'true');
  }
}
