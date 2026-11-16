// Port of sync-service/categories.js: last-write-wins on `lastModified`
// (diffForSync); server-newer → IndexedDB in one transaction (then reload the
// store), local-newer and local-only → bulk PUT to the server.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../index_db/simple_stores.dart';
import '../stores/category/category_notifier.dart';
import 'sync_diff.dart';

Future<void> categoriesInitialSync(ProviderContainer container) async {
  final categoryStore = container.read(categoryProvider.notifier);
  final (localData, serverData) = await (
    idbGetCategories(), // Fetch local data
    categoryStore.getServerCategories(), // Fetch server data
  ).wait;

  final diff = diffForSync(localData, serverData);

  // Execute batched updates and deletions
  if (diff.serverToLocalUpdates.isNotEmpty) {
    await idbPutMany('categories', diff.serverToLocalUpdates);
    categoryStore.getCategories();
  }

  if (diff.localToServerUpdates.isNotEmpty) {
    await categoryStore.insertManyCategoriesIntoServer(diff.localToServerUpdates);
  }
}
