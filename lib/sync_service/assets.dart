// Ports of sync-service/assets.js, asset-transactions.js and
// custom-assets-value.js: last-write-wins on `lastModified` (diffForSync).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../index_db/assets.dart';
import '../index_db/simple_stores.dart' show idbGetCustomAssetsValueList, idbPutMany;
import '../stores/assets/assets_notifier.dart';
import 'sync_diff.dart';

Future<void> assetsInitialSync(ProviderContainer container) async {
  final assetsStore = container.read(assetsProvider.notifier);
  final (localData, serverData) = await (idbGetAssets(), assetsStore.getServerAssets()).wait;
  final diff = diffForSync(localData, serverData);

  if (diff.serverToLocalUpdates.isNotEmpty) {
    await idbPutMany('assets', diff.serverToLocalUpdates);
    unawaited(assetsStore.getAssets());
  }

  if (diff.localToServerUpdates.isNotEmpty) {
    await assetsStore.insertManyAssetsIntoServer(diff.localToServerUpdates);
  }
}

Future<void> assetTransactionsInitialSync(ProviderContainer container) async {
  final assetsStore = container.read(assetsProvider.notifier);
  final (localData, serverData) =
      await (idbGetAssetTransactions(), assetsStore.getServerAssetTransactions()).wait;
  final diff = diffForSync(localData, serverData);

  if (diff.serverToLocalUpdates.isNotEmpty) {
    await idbPutMany('asset-transactions', diff.serverToLocalUpdates);
    unawaited(assetsStore.getAssetTransactions());
  }

  if (diff.localToServerUpdates.isNotEmpty) {
    await assetsStore.insertManyAssetTransactionsIntoServer(diff.localToServerUpdates);
  }
}

Future<void> customAssetsValueInitialSync(ProviderContainer container) async {
  final assetsStore = container.read(assetsProvider.notifier);
  final (localData, serverData) =
      await (idbGetCustomAssetsValueList(), assetsStore.getServerCustomAssetsValue()).wait;
  final diff = diffForSync(localData, serverData, key: 'key');

  if (diff.serverToLocalUpdates.isNotEmpty) {
    await idbPutMany('custom-assets-value', diff.serverToLocalUpdates);
    // the Vue version fetches the server's list again here and drops it, so
    // the new ones only show after a restart; what it means is this
    unawaited(assetsStore.getLocalAssetsValue());
  }

  if (diff.localToServerUpdates.isNotEmpty) {
    await assetsStore.insertManyCustomAssetsIntoServer(diff.localToServerUpdates);
  }
}
