// Port of sync-service/transactions.js: last-write-wins on `lastModified`
// (diffForSync). Server-newer records are written in bulk, then the store
// reloads; local-newer / local-only → bulk PUT.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../index_db/simple_stores.dart' show idbPutMany;
import '../index_db/transactions.dart' show idbGetTransactions;
import '../stores/transaction/transaction_notifier.dart';
import 'sync_diff.dart';

Future<void> transactionsInitialSync(ProviderContainer container) async {
  final transactionStore = container.read(transactionProvider.notifier);
  final (localData, serverRaw) = await (
    idbGetTransactions(), // Fetch local data
    transactionStore.getServerTransactionList(), // Fetch server data
  ).wait;
  final serverData = [
    for (final t in (serverRaw as List? ?? const [])) Map<String, dynamic>.from(t as Map),
  ];

  final diff = diffForSync(localData, serverData);

  // Execute batched updates and deletions
  if (diff.serverToLocalUpdates.isNotEmpty) {
    transactionStore.setFetchingTransaction(true);
    try {
      await idbPutMany('transactions', diff.serverToLocalUpdates);
      await transactionStore.getTransactionList();
    } finally {
      transactionStore.setFetchingTransaction(false);
    }
  }

  if (diff.localToServerUpdates.isNotEmpty) {
    await transactionStore.insertManyTransactionsIntoServer(diff.localToServerUpdates);
  }
}
