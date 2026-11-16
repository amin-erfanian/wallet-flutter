// Port of sync-service/sync-diff.js.
// Compares the local and server records by lastModified ("newer wins").
// Looks records up by key in a Map, so it stays fast with thousands of them.
import '../index_db/simple_stores.dart' show Rec;

/// JS `a > b` on possibly-missing numbers: undefined/null compare as NaN
/// (always false).
bool _newer(Object? a, Object? b) => a is num && b is num && a > b;

({List<Rec> serverToLocalUpdates, List<Rec> localToServerUpdates}) diffForSync(
  List<Rec> localData,
  List<Rec> serverData, {
  String key = 'id',
}) {
  final localByKey = {for (final item in localData) item[key]: item};
  final serverKeys = <Object?>{};

  final serverToLocalUpdates = <Rec>[];
  final localToServerUpdates = <Rec>[];

  for (final serverItem in serverData) {
    serverKeys.add(serverItem[key]);
    final localItem = localByKey[serverItem[key]];
    if (localItem == null ||
        _newer(serverItem['lastModified'], localItem['lastModified'])) {
      serverToLocalUpdates.add(serverItem);
    } else if (_newer(localItem['lastModified'], serverItem['lastModified'])) {
      localToServerUpdates.add(localItem);
    }
  }

  // local-only data
  for (final localItem in localData) {
    if (!serverKeys.contains(localItem[key])) localToServerUpdates.add(localItem);
  }

  return (
    serverToLocalUpdates: serverToLocalUpdates,
    localToServerUpdates: localToServerUpdates,
  );
}
