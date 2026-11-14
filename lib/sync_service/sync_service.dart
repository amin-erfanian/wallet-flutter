// Port of sync-service/index.js (useSyncService: initialSync + reloadAppData).
// Each feature phase registers its entity sync (resources, categories, ...) and
// its store reload into the same three groups the JS ran in order:
//   group 1 in parallel -> group 2 in parallel -> group 3 (budgets).
import 'package:flutter/foundation.dart';

import '../modules/storage_manager/local_storage.dart';

typedef SyncTask = Future<void> Function();

class SyncRegistry {
  /// profile, resources, categories, loans, assets, contacts, custom values, notes
  static final List<SyncTask> group1 = [];

  /// debts, checks, transactions, asset transactions
  static final List<SyncTask> group2 = [];

  /// budgets
  static final List<SyncTask> group3 = [];

  /// store reloads (categoryStore.getCategories(), ...)
  static final List<SyncTask> reloads = [];
}

Future<void> initialSync() async {
  try {
    await Future.wait(SyncRegistry.group1.map((t) => t()));
    await Future.wait(SyncRegistry.group2.map((t) => t()));
    await Future.wait(SyncRegistry.group3.map((t) => t()));
    localStorage.setItem('lastSyncDate', DateTime.now().toString());
  } catch (error) {
    debugPrint('initialSync: $error');
  }
}

void reloadAppData() {
  Future.wait(SyncRegistry.reloads.map((t) => t()));
}
