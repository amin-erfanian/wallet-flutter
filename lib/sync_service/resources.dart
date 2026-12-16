// Port of sync-service/resources.js: last-write-wins on `lastModified`
// (diffForSync). Server-newer records are written one by one, each compared
// again with the wallet as it is now (a transaction saved during the slow
// server request may have changed it). Local-newer / local-only → bulk PUT.
// The server's currentBalance replacing the local one is expected: it's
// derived again from the transactions after the sync (rebuildBalances).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../index_db/simple_stores.dart';
import '../stores/resource/resource_notifier.dart';
import 'sync_diff.dart';

bool _notOlder(Object? current, Object? incoming) =>
    current is num && incoming is num && current >= incoming;

Future<void> resourcesInitialSync(ProviderContainer container) async {
  final resourceStore = container.read(resourceProvider.notifier);
  final (localData, serverData) = await (
    idbGetResources(), // Fetch local data
    resourceStore.getServerResourceList(), // Fetch server data
  ).wait;

  // The JS iterated an undefined list here and threw, failing the sync
  if (serverData == null) throw StateError('resources: no server data');

  final diff = diffForSync(localData, serverData);

  if (diff.serverToLocalUpdates.isNotEmpty) {
    await Future.wait(diff.serverToLocalUpdates.map((item) async {
      final current = await idbGetResourceById(item['id'] as String?);
      if (current != null && _notOlder(current['lastModified'], item['lastModified'])) return;
      await idbUpdateResource(item);
    }));

    resourceStore.getResourceList();
  }

  if (diff.localToServerUpdates.isNotEmpty) {
    await resourceStore.insertManyResourceIntoServer(diff.localToServerUpdates);
  }
}
