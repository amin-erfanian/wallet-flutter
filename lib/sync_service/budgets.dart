// Port of sync-service/budgets.js: last-write-wins on `lastModified`
// (diffForSync) over the raw (unpopulated) budgets.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../index_db/budgets.dart';
import '../index_db/simple_stores.dart' show idbPutMany;
import '../stores/budgets/budget_notifier.dart';
import 'sync_diff.dart';

Future<void> budgetsInitialSync(ProviderContainer container) async {
  final budgetStore = container.read(budgetProvider.notifier);
  final (localData, serverData) = await (idbGetRawBudgets(), budgetStore.getServerBudgets()).wait;

  final diff = diffForSync(localData, serverData);
  if (diff.serverToLocalUpdates.isNotEmpty) {
    await idbPutMany('budgets', diff.serverToLocalUpdates);
    budgetStore.getBudgets();
  }
  if (diff.localToServerUpdates.isNotEmpty) {
    await budgetStore.insertManyBudgetsIntoServer(diff.localToServerUpdates);
  }
}
