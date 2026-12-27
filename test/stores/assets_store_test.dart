// The assets' store: buys and sells moving the count, the rates, the
// favorites, the orders, and the free plan's limits.
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/modules/event_bus/event_bus.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/schemas/asset_schema.dart';
import 'package:poolato/stores/assets/assets_notifier.dart';
import 'package:poolato/stores/user/user_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

Rec _rate(String key, String category, num price, {num change = 0, num? order}) => {
      'key': key,
      'name': 'n$key',
      'unit': 'u$key',
      'category': category,
      'priceInIRT': price,
      'change24h': change,
      'order': ?order,
    };

Rec _deal(String type, Object size, String key, {num price = 100}) =>
    {'type': type, 'size': size, 'assetValueKey': key, 'priceAt': price, 'date': '1405/1/1', 'description': ''};

Future<ProviderContainer> _setup(WidgetTester tester) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async => null,
  );
  SharedPreferences.setMockInitialValues({});
  LocalStorage.resetForTesting();
  await LocalStorage.init();
  setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()));
  await tester.pumpWidget(const ToastificationWrapper(child: MaterialApp(home: SizedBox())));
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.runAsync(() async {
    await dbPromise.putRecords('assets-value', [
      _rate('USD', 'currency', 100, change: 2, order: 2),
      _rate('EUR', 'currency', 120, change: -3, order: 1),
      _rate('GOLD', 'gold', 5000),
      _rate('BTC', 'crypto', 90000),
    ]);
    await dbPromise.putRecords('custom-assets-value', [
      _rate('CUSTOM-1', '', 7),
      {..._rate('CUSTOM-2', '', 7), 'isDeleted': true},
    ]);
    await container.read(assetsProvider.notifier).loadLocalAssetValues();
  });
  return container;
}

Future<void> _drainToasts(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('buys and sells move the count; the third asset is premium', (tester) async {
    final container = await _setup(tester);
    final store = container.read(assetsProvider.notifier);
    AssetsState state() => container.read(assetsProvider);
    Rec asset(String key) => state().myAssets.firstWhere((a) => a['key'] == key);
    Rec deal(num size) => state().assetTransactions.firstWhere((t) => t['size'] == size);

    await tester.runAsync(() async {
      await store.addAssetTransaction(_deal('buy', 0.1, 'USD'));
      await store.addAssetTransaction(_deal('buy', 0.2, 'USD'));
      // no float noise, and the rate's fields come along
      expect((asset('USD')['count'], asset('USD')['name']), (0.3, 'nUSD'));
      expect((asset('USD')['index'], state().totalAssetsValue), (0, 30));

      await expectLater(store.addAssetTransaction(_deal('sell', 1, 'USD')), throwsA(isA<AssetError>()));
      await expectLater(store.addAssetTransaction(_deal('sell', 1, 'GOLD')), throwsA(isA<AssetError>()));
      await expectLater(store.addAssetTransaction(_deal('buy', 0, 'USD')), throwsA(isA<SchemaValidationError>()));
      await expectLater(
          store.addAssetTransaction({..._deal('buy', 1, 'USD'), 'assetValueKey': null}),
          throwsA(isA<SchemaValidationError>().having((e) => e.message, 'message', 'انتخاب نوع دارایی الزامیست.')));
      expect(state().assetTransactions, hasLength(2));

      // the edited deal's difference, then its other direction
      final old = deal(0.2);
      await store.editAssetTransaction({...old, 'size': 2}, old);
      expect(asset('USD')['count'], 2.1);
      final edited = deal(2);
      await expectLater(
          store.editAssetTransaction({...edited, 'type': 'sell'}, edited), throwsA(isA<AssetError>()));
      expect(asset('USD')['count'], 2.1);
      // only a note: the count stays
      await store.editAssetTransaction({...edited, 'description': 'x'}, edited);
      expect((asset('USD')['count'], deal(2)['description']), (2.1, 'x'));

      await store.deleteAssetTransaction(deal(2));
      expect((asset('USD')['count'], state().assetTransactions.length), (0.1, 1));

      await store.addAssetTransaction(_deal('buy', 1, 'GOLD'));
      Object? asked;
      final sub = eventBus.subscribeOn(AppEvents.premiumPurchase, (m) => asked = m);
      await expectLater(store.addAssetTransaction(_deal('buy', 1, 'BTC')), throwsA(isA<PremiumPurchaseError>()));
      await expectLater(store.createCustomAssetValue({'name': 'a'}), throwsA(isA<PremiumPurchaseError>()));
      expect(asked, 'asset');
      sub.unsubscribe();
    });
    await _drainToasts(tester);
  });

  testWidgets('the orders, dragging, and the assets kept active', (tester) async {
    final container = await _setup(tester);
    final store = container.read(assetsProvider.notifier);
    AssetsState state() => container.read(assetsProvider);
    List<Object?> order() => [for (final a in state().sortedAssets) a['id']];

    await tester.runAsync(() async {
      await dbPromise.putRecords('assets', [
        for (final (i, key) in ['USD', 'GOLD', 'BTC'].indexed)
          {'id': key, 'key': key, 'title': '', 'count': 1, 'index': i, 'isDeleted': false, 'lastModified': 1},
      ]);
      await store.getAssets();
      expect(order(), ['USD', 'GOLD', 'BTC']);
      store.setSortMode('value');
      expect(order(), ['BTC', 'GOLD', 'USD']);
      expect(localStorage.getItem('asset-sort-mode'), 'value');
      store.setSortMode('custom');

      final [usd, gold, btc] = state().sortedAssets;
      await store.reorderAssets([gold, usd, btc]);
      expect(order(), ['GOLD', 'USD', 'BTC']);
      // only the moved ones are saved again
      final saved = {for (final a in await dbPromise.getAllRecords('assets')) a['id']: a['lastModified']};
      expect(saved['BTC'], 1);
      expect(saved['USD'], greaterThan(1));

      await store.setActiveAssets(['BTC', 'USD']);
      expect([for (final a in activeAssetsFirst(state().sortedAssets)) a['id']], ['USD', 'BTC', 'GOLD']);
      expect(container.read(userProvider).data['hasCompletedAssetSelection'], true);

      // an asset goes with its deals
      await dbPromise.putRecord('asset-transactions', {..._deal('buy', 1, 'USD'), 'id': 't1'});
      await store.getAssetTransactions();
      expect(state().assetTransactions, hasLength(1));
      await store.deleteAsset(state().myAssets.firstWhere((a) => a['id'] == 'USD'));
      await store.getAssetTransactions();
      expect(order(), ['GOLD', 'BTC']);
      expect(state().assetTransactions, isEmpty);
    });
    await _drainToasts(tester);
  });

  testWidgets('the rates: categories, favorites, and the custom ones', (tester) async {
    final container = await _setup(tester);
    final store = container.read(assetsProvider.notifier);
    AssetsState state() => container.read(assetsProvider);
    List<Object?> favorites() => [for (final a in state().favoriteAssets) a['key']];

    final categories = {
      for (final c in state().assetsByCategory) c.key: [for (final a in c.items) a['key']],
    };
    expect(categories['currency'], ['EUR', 'USD']);
    expect(categories['custom'], ['CUSTOM-1']);

    await tester.runAsync(() async {
      for (final key in ['USD', 'EUR', 'GOLD', 'USD']) {
        await store.updateAssetFavorite(key, true);
      }
      expect(favorites(), ['USD', 'EUR', 'GOLD']);
      await store.reorderFavorites(['GOLD', 'USD', 'EUR']);
      store.setFavoriteSortMode('gain');
      expect(favorites(), ['USD', 'GOLD', 'EUR']);
      store.setFavoriteSortMode('loss');
      expect(favorites(), ['EUR', 'GOLD', 'USD']);
      store.setFavoriteSortMode('custom');
      await store.updateAssetFavorite('USD', false);

      // kept over a restart
      await store.getLocalAssetsValue();
      expect(favorites(), ['GOLD', 'EUR']);
      // with the favorites' own record, as in the Vue store
      expect(state().assetsValue, hasLength(6));

      // a custom rate goes with the asset made of it
      await dbPromise.putRecord(
          'assets', {'id': 'c', 'key': 'CUSTOM-1', 'title': '', 'count': 2, 'index': 0, 'isDeleted': false});
      await store.getAssets();
      expect((state().myAssets.single['name'], state().totalAssetsValue), ('nCUSTOM-1', 14));
      await store.deleteCustomAssetValue(state().assetsValue.firstWhere((a) => a['key'] == 'CUSTOM-1'));
      expect(state().myAssets, isEmpty);
      expect(state().assetsValue, hasLength(5));

      // offline: the stored rates stay
      await store.getAssetsValue(showErrorNotification: false);
      expect(state().assetsValue, hasLength(5));
    });
    await _drainToasts(tester);
  });
}
