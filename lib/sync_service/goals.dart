// Ports of sync-service/goals.js and sync-service/goal-entries.js:
// last-write-wins on `lastModified` (diffForSync). A server that can't be
// reached (or doesn't serve goals yet) is skipped until the next sync instead
// of failing the whole sync. Each entry syncs on its own, so two devices
// adding entries to the same goal offline both keep theirs.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../index_db/goals.dart';
import '../index_db/simple_stores.dart' show idbPutMany;
import '../stores/goal/goal_notifier.dart';
import 'sync_diff.dart';

Future<void> goalsInitialSync(ProviderContainer container) async {
  final goalStore = container.read(goalProvider.notifier);
  final (localData, serverData) = await (idbGetGoals(), goalStore.getServerGoals()).wait;
  if (serverData == null) return;

  final diff = diffForSync(localData, serverData);
  if (diff.serverToLocalUpdates.isNotEmpty) {
    await idbPutMany('goals', diff.serverToLocalUpdates);
    await goalStore.loadGoals();
  }
  if (diff.localToServerUpdates.isNotEmpty) {
    await goalStore.insertManyGoalsIntoServer(diff.localToServerUpdates);
  }
}

Future<void> goalEntriesInitialSync(ProviderContainer container) async {
  final goalStore = container.read(goalProvider.notifier);
  final (localData, serverData) = await (idbGetGoalEntries(), goalStore.getServerGoalEntries()).wait;
  if (serverData == null) return;

  final diff = diffForSync(localData, serverData);
  if (diff.serverToLocalUpdates.isNotEmpty) {
    await idbPutMany('goalEntries', diff.serverToLocalUpdates);
    await goalStore.loadGoalEntries();
  }
  if (diff.localToServerUpdates.isNotEmpty) {
    await goalStore.insertManyGoalEntriesIntoServer(diff.localToServerUpdates);
  }
}
