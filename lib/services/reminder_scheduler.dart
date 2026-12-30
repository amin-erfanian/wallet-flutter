// Port of services/reminder-scheduler.js: makes the device's pending
// notifications match the saved reminders for the next few weeks (loans,
// notes, checks and contacts' settlement due dates), and marks who delivers
// each reminder: this Android device, or the server's push. One run at a
// time; calls during a run get one more run after it, so the last change is
// always scheduled.
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../composables/use_main_currency.dart';
import '../constants/reminder.dart';
import '../index_db/database_provider.dart';
import '../index_db/loans.dart';
import '../index_db/reminders.dart';
import '../index_db/simple_stores.dart' show Rec, idbGetContacts, idbGetNotes, idbGetResources;
import '../index_db/transactions.dart' show idbGetTransactions;
import '../modules/storage_manager/local_storage.dart';
import '../utilities/credit_bill_utilities.dart';
import '../utilities/credit_wallet_utilities.dart' show isCreditWallet;
import '../utilities/error_reporter.dart';
import '../utilities/reminder_utilities.dart';
import 'notification_service.dart';

const int _day = 24 * 60 * 60 * 1000;

/// What the scheduler reads from the app: set by app.dart.
class ReminderSchedulerHooks {
  /// The providers (the main currency for the texts, the reminder store to
  /// reload after delivery changes).
  static ProviderContainer? container;

  /// Reloads the reminder store (useReminderStore().loadReminders()).
  static Future<void> Function()? reloadReminders;

  /// idbGetPopulatedChecks: checks with their contacts (app.dart sets it).
  static Future<List<Rec>> Function() getChecks = () => dbPromise.getAllRecords('checks');
}

// this install's id, so a device only gives back the reminders it claimed
const String _deviceIdKey = 'reminderDeviceId';

String _getDeviceId() {
  var id = localStorage.getItem(_deviceIdKey);
  if (id == null || id.isEmpty) {
    final random = math.Random();
    const chars = '0123456789abcdefghijklmnopqrstuvwxyz';
    final suffix = String.fromCharCodes([for (var i = 0; i < 8; i++) chars.codeUnitAt(random.nextInt(36))]);
    id = 'android-${DateTime.now().millisecondsSinceEpoch}-$suffix';
    localStorage.setItem(_deviceIdKey, id);
  }
  return id;
}

num _ms(Object? v) => v is num ? v : 0;

/// The reminders whose delivery changes: the ones this device schedules
/// become Android's (claimed, or the claim renewed after a week), and the
/// ones it claimed but no longer schedules (no permission, cut by the limit)
/// go back to the server's push. A fresh claim of another device is left
/// alone, so two phones don't take it from each other on every run.
List<Rec> getDeliveryChanges(List<Rec> reminders, Set<Object?> scheduledIds, int now, {String? deviceId}) {
  final device = deviceId ?? _getDeviceId();
  bool isFresh(Rec r) => now - _ms(r['deliveredByAt']) < REMINDER_SCHEDULE_DAYS * _day;

  return [
    for (final reminder in reminders)
      ...() {
        final isAndroid = reminder['deliveredBy'] == REMINDER_DELIVERY['ANDROID'];
        final isOwn = reminder['deliveredByDevice'] == device;

        if (scheduledIds.contains(reminder['id'])) {
          final isRenewDue = now - _ms(reminder['deliveredByAt']) >= REMINDER_CLAIM_RENEW_DAYS * _day;
          if (isAndroid && isFresh(reminder) && (!isOwn || !isRenewDue)) return const <Rec>[];
          return [
            {
              ...reminder,
              'deliveredBy': REMINDER_DELIVERY['ANDROID'],
              'deliveredByDevice': device,
              'deliveredByAt': now,
              'lastModified': now,
            },
          ];
        }

        if (!isAndroid || !isOwn) return const <Rec>[];
        return [
          {
            ...reminder,
            'deliveredBy': REMINDER_DELIVERY['SERVER'],
            'deliveredByDevice': null,
            'deliveredByAt': now,
            'lastModified': now,
          },
        ];
      }(),
  ];
}

Rec _plain(Rec r) => Map<String, dynamic>.from(jsonDecode(jsonEncode(r)) as Map);

// saved for the next sync; the store shows them too
Future<void> _saveDeliveryChanges(List<Rec> changes) async {
  if (changes.isEmpty) return;
  await idbPutReminders([for (final c in changes) _plain(c)]);
  await ReminderSchedulerHooks.reloadReminders?.call();
}

// pending notifications this scheduler owns: its own, and the ones the old
// global "installment" and "daily" reminder settings scheduled
const List<String> _ownedTypes = ['reminder', 'loan', 'daily-reminder'];
bool _isOwnedNotification(PendingNotification n) => _ownedTypes.contains(n.extra['type']);

Map<Object?, List<Rec>> _groupByTarget(Iterable<Rec> reminders) {
  final groups = <Object?, List<Rec>>{};
  for (final reminder in reminders) {
    groups.putIfAbsent((reminder['target'] as Map?)?['id'], () => []).add(reminder);
  }
  return groups;
}

Iterable<Rec> _ofType(List<Rec> reminders, String type) =>
    reminders.where((r) => (r['target'] as Map?)?['type'] == type);

/// Repeating ones: they go on even when the app isn't opened for weeks.
List<ScheduledNotification> buildDailyNotifications(List<Rec> reminders) => [
      for (final reminder in _ofType(reminders, 'daily'))
        ScheduledNotification(
          id: toNotificationId('${reminder['id']}'),
          on: parseTime(reminder['time']),
          title: dailyReminderContent.title,
          body: dailyReminderContent.body,
          extra: {'type': 'reminder', 'target': 'daily', 'reminderId': reminder['id'], 'route': '/'},
        ),
    ];

List<ScheduledNotification> buildLoanNotifications(
    List<Rec> loans, List<Rec> reminders, ReminderWindow window, MainCurrency main) {
  final byLoan = _groupByTarget(_ofType(reminders, 'loan'));
  return [
    for (final loan in loans)
      for (final occurrence in getLoanReminderOccurrences(loan, byLoan[loan['id']] ?? const [], window))
        () {
          final content = getLoanReminderContent(loan, occurrence, main);
          return ScheduledNotification(
            id: toNotificationId('${occurrence.reminder['id']}:${occurrence.number}'),
            at: occurrence.fireAt,
            title: content.title,
            body: content.body,
            extra: {
              'type': 'reminder',
              'target': 'loan',
              'loanId': loan['id'],
              'reminderId': occurrence.reminder['id'],
              'route': '/tools/loan/${loan['id']}',
            },
          );
        }(),
  ];
}

List<ScheduledNotification> buildNoteNotifications(List<Rec> notes, List<Rec> reminders, ReminderWindow window) {
  final byNote = _groupByTarget(_ofType(reminders, 'note'));
  return [
    for (final note in notes)
      for (final occurrence in getNoteReminderOccurrences(note, byNote[note['id']] ?? const [], window))
        () {
          final content = getNoteReminderContent(note, occurrence);
          return ScheduledNotification(
            id: toNotificationId('${occurrence.reminder['id']}'),
            at: occurrence.fireAt,
            title: content.title,
            body: content.body,
            extra: {
              'type': 'reminder',
              'target': 'note',
              'noteId': note['id'],
              'reminderId': occurrence.reminder['id'],
              'route': '/tools/notes',
            },
          );
        }(),
  ];
}

List<ScheduledNotification> buildCheckNotifications(
    List<Rec> checks, List<Rec> reminders, ReminderWindow window, MainCurrency main) {
  final byCheck = _groupByTarget(_ofType(reminders, 'check'));
  return [
    for (final check in checks)
      for (final occurrence in getCheckReminderOccurrences(check, byCheck[check['id']] ?? const [], window))
        () {
          final content = getCheckReminderContent(check, occurrence, main);
          return ScheduledNotification(
            id: toNotificationId('${occurrence.reminder['id']}'),
            at: occurrence.fireAt,
            title: content.title,
            body: content.body,
            extra: {
              'type': 'reminder',
              'target': 'check',
              'checkId': check['id'],
              'reminderId': occurrence.reminder['id'],
              'route': '/tools/check/${check['id']}',
            },
          );
        }(),
  ];
}

/// A contact's dues: a list, or a single one from older versions.
List<Rec> contactDues(Rec contact) {
  final dues = contact['dues'];
  if (dues is List) return [for (final d in dues) if (d is Map) Map<String, dynamic>.from(d)];
  if (dues is Map) return [Map<String, dynamic>.from(dues)];
  return const [];
}

// a contact's settlement due dates, each with reminders of its own
List<ScheduledNotification> buildDueNotifications(
    List<Rec> contacts, List<Rec> reminders, ReminderWindow window, MainCurrency main) {
  final byDue = _groupByTarget(_ofType(reminders, 'debt'));
  return [
    for (final contact in contacts)
      for (final due in contactDues(contact))
        for (final occurrence in getDueReminderOccurrences(due, byDue[due['id']] ?? const [], window))
          () {
            final content = getDueReminderContent(contact, due, occurrence, main);
            return ScheduledNotification(
              id: toNotificationId('${occurrence.reminder['id']}'),
              at: occurrence.fireAt,
              title: content.title,
              body: content.body,
              extra: {
                'type': 'reminder',
                'target': 'debt',
                'contactId': contact['id'],
                'dueId': due['id'],
                'reminderId': occurrence.reminder['id'],
                'route': '/tools/debt/${contact['id']}',
              },
            );
          }(),
  ];
}

// a credit wallet's bills, worked out from its transactions; those are only
// read when a wallet has reminders
Future<List<ScheduledNotification>> buildCreditNotifications(
    List<Rec> reminders, ReminderWindow window, MainCurrency main) async {
  final byWallet = _groupByTarget(_ofType(reminders, 'credit'));
  if (byWallet.isEmpty) return const [];

  final (resources, transactions) = await (idbGetResources(), idbGetTransactions()).wait;
  return [
    for (final wallet in resources)
      if (isCreditWallet(wallet) && wallet['isDeleted'] != true && byWallet.containsKey(wallet['id']))
        for (final occurrence in getCreditReminderOccurrences(
            getCreditStatement(wallet, transactions), byWallet[wallet['id']]!, window))
          () {
            final content = getCreditReminderContent(wallet, occurrence, main);
            return ScheduledNotification(
              id: toNotificationId('${occurrence.reminder['id']}:${occurrence.bill.month}'),
              at: occurrence.fireAt,
              title: content.title,
              body: content.body,
              extra: {
                'type': 'reminder',
                'target': 'credit',
                'walletId': wallet['id'],
                'reminderId': occurrence.reminder['id'],
                'route': '/tools/resources/credit/${wallet['id']}',
              },
            );
          }(),
  ];
}

/// Makes the device's pending notifications match the saved reminders for
/// the next few weeks. Android only: the PWA gets its reminders from the
/// server.
Future<void> _syncPendingNotifications() async {
  if (!notificationService.isNative) return;
  final isGranted = await notificationService.getPermissionStatus() == 'granted';

  final (reminders, loans, notes, checks, contacts) =
      await (idbGetReminders(), idbGetLoans(), idbGetNotes(), ReminderSchedulerHooks.getChecks(), idbGetContacts()).wait;

  final now = DateTime.now();
  final ReminderWindow window = (from: now, to: now.add(const Duration(days: REMINDER_SCHEDULE_DAYS)));
  final active = [for (final r in reminders) if (r['isDeleted'] != true) r];

  // without permission nothing is scheduled here: the server sends them
  if (!isGranted) {
    await _saveDeliveryChanges(getDeliveryChanges(active, const {}, now.millisecondsSinceEpoch));
    return;
  }

  final main = ReminderSchedulerHooks.container?.read(mainCurrencyProvider) ?? const MainCurrency(mainCurrency: null);
  bool alive(Rec r) => r['isDeleted'] != true;
  final daily = buildDailyNotifications(active);
  final all = [
    ...buildLoanNotifications(loans.where(alive).toList(), active, window, main),
    ...buildNoteNotifications(notes.where(alive).toList(), active, window),
    ...buildCheckNotifications(checks.where(alive).toList(), active, window, main),
    ...buildDueNotifications(contacts.where(alive).toList(), active, window, main),
    ...await buildCreditNotifications(active, window, main),
  ];
  // stable, like the JS sort
  final indexed = [for (var i = 0; i < all.length; i++) (i, all[i])]
    ..sort((a, b) {
      final d = a.$2.at!.compareTo(b.$2.at!);
      return d != 0 ? d : a.$1 - b.$1;
    });
  final sorted = [for (final e in indexed) e.$2];
  // the soonest ones, if there are more than Android keeps
  final limit = MAX_SCHEDULED_REMINDERS - daily.length;
  final wanted = [...daily, ...sorted.take(limit)];

  final wantedIds = {for (final n in wanted) n.id};
  final pending = await notificationService.getPendingNotifications();
  final stale = [
    for (final n in pending)
      if (_isOwnedNotification(n) && !wantedIds.contains(n.id)) n.id,
  ];

  await notificationService.cancelBatch(stale);
  // the same id replaces a pending one, so changed text or time updates it
  await notificationService.scheduleBatch(wanted);

  // this device sends every reminder it has, except the ones only past the
  // limit: those stay the server's until they come closer
  final scheduledIds = {for (final n in wanted) n.extra['reminderId']};
  final cutIds = {
    for (final n in sorted.skip(limit))
      if (!scheduledIds.contains(n.extra['reminderId'])) n.extra['reminderId'],
  };
  final deliveredHere = {for (final r in active) if (!cutIds.contains(r['id'])) r['id']};
  await _saveDeliveryChanges(getDeliveryChanges(active, deliveredHere, now.millisecondsSinceEpoch));
}

Future<void>? _running;
bool _isQueued = false;

Future<void> rescheduleReminders() {
  if (_running != null) {
    _isQueued = true;
    return _running!;
  }

  _running = () async {
    do {
      _isQueued = false;
      try {
        await _syncPendingNotifications();
      } catch (error, stack) {
        reportError(error, stackTrace: stack, context: {'where': '[ReminderScheduler] rescheduling failed'});
      }
    } while (_isQueued);
    _running = null;
  }();

  return _running!;
}
