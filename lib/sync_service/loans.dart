// Ports of sync-service/loans.js and sync-service/reminders.js:
// last-write-wins on `lastModified` (diffForSync).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../index_db/loans.dart';
import '../index_db/reminders.dart';
import '../index_db/simple_stores.dart' show Rec, idbPutMany;
import '../services/reminder_scheduler.dart';
import '../services/reminder_service.dart' as reminder_service;
import '../stores/loan/loan_notifier.dart';
import '../stores/reminder/reminder_notifier.dart';
import '../utilities/error_reporter.dart';
import 'sync_diff.dart';

Future<void> loansInitialSync(ProviderContainer container) async {
  final loanStore = container.read(loanProvider.notifier);
  final (localData, serverData) = await (idbGetLoans(), loanStore.getServerLoans()).wait;

  final diff = diffForSync(localData, serverData);

  if (diff.serverToLocalUpdates.isNotEmpty) {
    await idbPutMany('loans', diff.serverToLocalUpdates);
    unawaited(loanStore.getLoans());
  }

  if (diff.localToServerUpdates.isNotEmpty) {
    await loanStore.insertManyLoansIntoServer(diff.localToServerUpdates);
  }

  // installments paid or changed on another device move the reminders
  if (diff.serverToLocalUpdates.isNotEmpty) unawaited(rescheduleReminders());
}

// Deleted reminders are synced too (isDeleted), so a deletion reaches the
// other devices
Future<void> _syncReminders(ProviderContainer container) async {
  final (localData, serverRes) = await (idbGetReminders(), reminder_service.getReminders()).wait;
  final serverData = [for (final r in serverRes as List) Map<String, dynamic>.from(r as Map)];

  final diff = diffForSync(localData, serverData);

  if (diff.serverToLocalUpdates.isNotEmpty) {
    await idbPutMany('reminders', diff.serverToLocalUpdates);
    await container.read(reminderProvider.notifier).loadReminders();
    // reminders made or changed on another device
    unawaited(rescheduleReminders());
  }

  if (diff.localToServerUpdates.isNotEmpty) {
    await reminder_service.insertManyRemindersIntoServer(<Rec>[...diff.localToServerUpdates]);
  }
}

// A failed reminder sync (a server without /reminders yet, too) doesn't fail
// the whole sync: the reminders stay on the device and go up next time
Future<void> remindersInitialSync(ProviderContainer container) async {
  try {
    await _syncReminders(container);
  } catch (error, stack) {
    reportError(error, stackTrace: stack, context: {'where': '[ReminderSync] sync failed'});
  }
}
