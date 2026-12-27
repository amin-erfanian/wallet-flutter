// Ports of indexDB/assets.js and indexDB/asset-transactions.js (same function
// names). An asset is stored with its rate's key; a populated one has the
// rate's fields (name, unit, price) over its own. The rates themselves are in
// simple_stores.dart.
import 'database_provider.dart';
import 'simple_stores.dart' show Rec, idbGetAssetValueByKey, idbGetCustomAssetValueByKey;

// ---------- assets.js ----------
Future<Rec?> _getAssetValueByKey(Object? key) =>
    key is String && key.startsWith('CUSTOM-') ? idbGetCustomAssetValueByKey(key) : idbGetAssetValueByKey(key as String?);

Future<Rec> _populated(Rec asset) async => {...asset, ...?await _getAssetValueByKey(asset['key'])};

Future<List<Rec>> idbGetAssets() => dbPromise.getAllRecords('assets');

Future<List<Rec>> idbGetPopulatedAssets() async => Future.wait((await idbGetAssets()).map(_populated));

Future<Rec> idbUpdateAsset(Rec asset) async {
  await dbPromise.putRecord('assets', asset);
  return _populated(asset);
}

// ---------- asset-transactions.js ----------
Future<List<Rec>> idbGetAssetTransactions() => dbPromise.getAllRecords('asset-transactions');

/// Adds the transaction only when its id isn't stored yet.
Future<void> idbStoreAssetTransaction(Rec transaction) => dbPromise.transaction(() async {
      final existing = await dbPromise.getRecord('asset-transactions', transaction['id']);
      if (existing == null) await dbPromise.putRecord('asset-transactions', transaction);
    });

Future<void> idbUpdateAssetTransaction(Rec transaction) => dbPromise.putRecord('asset-transactions', transaction);
