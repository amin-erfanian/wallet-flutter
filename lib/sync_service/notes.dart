// Ports of sync-service/notes.js and sync-service/checks.js: last-write-wins
// on `lastModified` (diffForSync).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../index_db/checks.dart';
import '../index_db/simple_stores.dart' show idbGetNotes, idbPutMany;
import '../services/reminder_scheduler.dart';
import '../stores/check/check_notifier.dart';
import '../stores/note/note_notifier.dart';
import 'sync_diff.dart';

Future<void> notesInitialSync(ProviderContainer container) async {
  final noteStore = container.read(noteProvider.notifier);
  final (localData, serverData) = await (idbGetNotes(), noteStore.getServerNotes()).wait;
  final diff = diffForSync(localData, serverData);

  if (diff.serverToLocalUpdates.isNotEmpty) {
    await idbPutMany('notes', diff.serverToLocalUpdates);
    unawaited(noteStore.loadNotes());
    // notes changed or done on another device move their reminders
    unawaited(rescheduleReminders());
  }

  if (diff.localToServerUpdates.isNotEmpty) {
    await noteStore.insertManyNotesIntoServer(diff.localToServerUpdates);
  }
}

Future<void> checksInitialSync(ProviderContainer container) async {
  final checkStore = container.read(checkProvider.notifier);
  final (localData, serverData) = await (idbGetChecks(), checkStore.getServerChecks()).wait;
  final diff = diffForSync(localData, serverData);

  if (diff.serverToLocalUpdates.isNotEmpty) {
    await idbPutMany('checks', diff.serverToLocalUpdates);
    unawaited(checkStore.loadChecks());
    // checks changed or settled on another device move their reminders
    unawaited(rescheduleReminders());
  }

  if (diff.localToServerUpdates.isNotEmpty) {
    await checkStore.insertManyChecksIntoServer(diff.localToServerUpdates);
  }
}
