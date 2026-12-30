// Port of sync-service/index.js (useSyncService: initialSync, reloadAppData,
// prepareBalances, rebuildBalances, syncProgress).
// Each feature phase registers its entity sync (resources, categories, ...) and
// its store reload into the same three groups the JS ran in order:
//   group 1 in parallel -> group 2 in parallel -> group 3 (budgets),
// then the balances are rebuilt from the local transactions.
import 'package:flutter/foundation.dart';

import '../modules/storage_manager/local_storage.dart';
import '../utilities/error_reporter.dart';

typedef SyncTask = Future<void> Function();

/// How many wallets / contacts were migrated to derived balances.
typedef MigratedBalances = ({int wallets, int contacts});

/// Keyed by entity name (e.g. 'profile', 'resources') so registering again
/// (a new ProviderContainer, tests) replaces instead of duplicating.
/// Insertion order is kept, like the JS arrays.
class SyncRegistry {
  /// profile, resources, categories, loans, assets, contacts, custom values,
  /// notes, goals, goalEntries
  static final Map<String, SyncTask> group1 = {};

  /// debts, checks, transactions, assetTransactions
  static final Map<String, SyncTask> group2 = {};

  /// budgets
  static final Map<String, SyncTask> group3 = {};

  /// store reloads (categoryStore.getCategories(), ...)
  static final Map<String, SyncTask> reloads = {};

  /// rebuildBalances() body: idbRepointContactReferences +
  /// idbRebuildWalletBalances + idbRebuildContactBalances (+ store reloads).
  /// Set by the balance ledger in Phase 5; until then nothing to rebuild.
  static Future<MigratedBalances> Function({required bool allowMigration})?
      rebuildBalances;

  /// prepareBalances() check: some wallet/contact still lacks an opening
  /// balance (data from before derived balances). Set in Phase 5.
  static Future<bool> Function()? needsBalanceMigration;

  /// After every sync: transactions made on another device change the credit
  /// wallets' bills, so their reminders are scheduled again.
  static void Function()? onSynced;
}

/// Progress weights of the JS sync (they roughly follow how long each step
/// takes). Group 1 shares its 20 between its tasks.
const Map<String, double> _group2Weights = {
  'debts': 3,
  'checks': 3,
  'transactions': 45,
  'assetTransactions': 4,
};

/// Progress of the running sync, shown by the initial sync overlay (0-100).
/// `done` grows as steps finish, `next` is where the running phase ends.
class SyncProgress extends ChangeNotifier {
  double _done = 0, _next = 0;
  String _step = '';

  double get done => _done;
  double get next => _next;
  String get step => _step;

  void set({double? done, double? next, String? step}) {
    _done = done ?? _done;
    _next = next ?? _next;
    _step = step ?? _step;
    notifyListeners();
  }
}

final SyncProgress syncProgress = SyncProgress();

void _startPhase(String step, double weight) =>
    syncProgress.set(step: step, next: syncProgress.done + weight);

Future<T> _track<T>(double weight, Future<T> task) async {
  final result = await task;
  syncProgress.set(done: syncProgress.done + weight);
  return result;
}

/// Derives the wallet and contact balances from the local transactions,
/// replacing whatever balances a sync brought. Wallets and contacts from
/// before derived balances are migrated only when the local data is complete.
Future<MigratedBalances> rebuildBalances({required bool allowMigration}) async {
  final rebuild = SyncRegistry.rebuildBalances;
  if (rebuild == null) return (wallets: 0, contacts: 0);
  try {
    return await rebuild(allowMigration: allowMigration);
  } catch (error, stack) {
    reportError(error, stackTrace: stack, context: {'where': 'Failed to rebuild balances'});
    return (wallets: 0, contacts: 0);
  }
}

// Shared by every caller, so two syncs never overlap
Future<bool>? _runningSync;

/// Whether a sync is running right now.
bool get isSyncRunning => _runningSync != null;

/// Completes with whether every step of the sync succeeded.
Future<bool> initialSync() {
  return _runningSync ??= _syncAll().whenComplete(() => _runningSync = null);
}

Future<bool> _syncAll() async {
  syncProgress.set(done: 0, next: 0, step: '');

  var isSyncComplete = false;
  try {
    _startPhase('در حال دریافت حساب‌ها و دسته‌بندی‌ها', 20);
    final group1 = SyncRegistry.group1.values.toList();
    await Future.wait(group1.map((t) => _track(20 / group1.length, t())));

    _startPhase('در حال دریافت تراکنش‌ها', 55);
    await Future.wait(SyncRegistry.group2.entries
        .map((e) => _track(_group2Weights[e.key] ?? 0, e.value())));

    _startPhase('در حال دریافت بودجه‌ها', 5);
    await Future.wait(SyncRegistry.group3.values.map((t) => _track(5, t())));

    localStorage.setItem('lastSyncDate', DateTime.now().toString());
    isSyncComplete = true;
  } catch (error) {
    debugPrint('initialSync: $error');
  }

  _startPhase('در حال محاسبه موجودی حساب‌ها', 15);
  final migrated =
      await _track(15, rebuildBalances(allowMigration: isSyncComplete));
  // push the new opening balances now, so other devices adopt them instead
  // of migrating on their own
  if (migrated.wallets > 0) {
    await SyncRegistry.group1['resources']?.call().catchError((Object e) => debugPrint('$e'));
  }
  if (migrated.contacts > 0) {
    await SyncRegistry.group1['contacts']?.call().catchError((Object e) => debugPrint('$e'));
  }

  SyncRegistry.onSynced?.call();

  return isSyncComplete;
}

/// Migrates the wallets and contacts from before derived balances, on the
/// local data as of the last sync. A sync already running (one started by
/// login) rebuilds when it ends.
Future<void> prepareBalances() async {
  if (_runningSync != null) return;
  final needsMigration = await SyncRegistry.needsBalanceMigration?.call() ?? false;
  if (needsMigration) await rebuildBalances(allowMigration: true);
}

Future<void> reloadAppData() async {
  await Future.wait(SyncRegistry.reloads.values.map((t) => t()));
}
