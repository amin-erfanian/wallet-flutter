import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/index_db/simple_stores.dart';
import 'package:poolato/index_db/transactions.dart';
import 'package:poolato/modules/event_bus/event_bus.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/stores/resource/resource_notifier.dart';
import 'package:poolato/stores/shared/shared_notifier.dart';
import 'package:poolato/stores/user/user_notifier.dart';
import 'package:poolato/utilities/bank_logo_utilities.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

Future<ProviderContainer> _setup(WidgetTester tester, [Map<String, Object> prefs = const {}]) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async => null,
  );
  SharedPreferences.setMockInitialValues(prefs);
  LocalStorage.resetForTesting();
  await LocalStorage.init();
  setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()));
  await tester.pumpWidget(const ToastificationWrapper(child: MaterialApp(home: SizedBox())));
  final container = ProviderContainer();
  addTearDown(container.dispose);
  return container;
}

Future<void> _drainToasts(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

Rec _wallet(String id, {Object? balance = 0, Object? opening, int index = 0, Map<String, dynamic> extra = const {}}) => {
      'id': id,
      'name': 'w$id',
      'currentBalance': balance,
      'openingBalance': ?opening,
      'currency': 'تومان',
      'type': 'cash',
      'icon': 'wallet',
      'color': 'blue',
      'index': index,
      'lastModified': 1,
      ...extra,
    };

void main() {
  testWidgets('create: opening = typed balance; free users get two wallets', (tester) async {
    final container = await _setup(tester);
    final store = container.read(resourceProvider.notifier);
    Object? published;
    final sub = eventBus.subscribeOn(AppEvents.premiumPurchase, (m) => published = m);
    addTearDown(sub.unsubscribe);

    await tester.runAsync(() async {
      await store.createResource({'name': 'نقد', 'currentBalance': '1,500', 'currency': 'تومان', 'type': 'cash', 'icon': 'wallet', 'color': 'blue'});
      await store.createResource({'name': 'بانک', 'currentBalance': 0, 'currency': 'تومان', 'type': 'bank', 'icon': 'bank', 'color': 'blue'});
    });
    final list = container.read(resourceProvider).resourceList;
    expect(list, hasLength(2));
    expect(list[0]['currentBalance'], 1500);
    expect(list[0]['openingBalance'], 1500);
    expect(list.map((r) => r['index']), [0, 1]);

    Object? error;
    await tester.runAsync(() async {
      try {
        await store.createResource({'name': 'سوم', 'currentBalance': 0, 'currency': 'تومان', 'icon': 'x', 'color': 'y'});
      } catch (e) {
        error = e;
      }
    });
    expect(error, isA<PremiumPurchaseError>());
    expect(published, 'resource');
  });

  testWidgets('a missing name toasts and throws the yup message', (tester) async {
    final container = await _setup(tester);
    Object? error;
    await tester.runAsync(() async {
      try {
        await container.read(resourceProvider.notifier).createResource(
            {'currentBalance': 0, 'currency': 'تومان', 'icon': 'x', 'color': 'y'});
      } catch (e) {
        error = e;
      }
    });
    expect('$error', 'نام کیف پول الزامیست.');
    await _drainToasts(tester);
  });

  testWidgets('edit keeps the stored balance; delete marks it deleted', (tester) async {
    final container = await _setup(tester);
    final store = container.read(resourceProvider.notifier);
    await tester.runAsync(() async {
      await idbUpdateResource(_wallet('a', balance: 700, opening: 100));
      await store.getResourceList();
      await store.editResource({..._wallet('a', balance: 5), 'name': 'renamed'});
    });
    final edited = container.read(resourceProvider).resourceList.single;
    expect(edited['name'], 'renamed');
    expect(edited['currentBalance'], 700);
    expect(edited['openingBalance'], 100);
    expect(edited['smsPhoneNumbers'], isEmpty);

    await tester.runAsync(() => store.deleteResource(edited));
    expect(container.read(resourceProvider).resourceList, isEmpty);
    expect(container.read(resourceProvider).allResources.single['isDeleted'], true);
    final stored = await tester.runAsync(() => idbGetResourceById('a'));
    expect(stored!['isDeleted'], true);
  });

  testWidgets('idbStoreResource never replaces a stored wallet', (tester) async {
    await _setup(tester);
    await tester.runAsync(() async {
      await idbStoreResource(_wallet('a', balance: 1));
      await idbStoreResource(_wallet('a', balance: 2));
    });
    final stored = await tester.runAsync(() => idbGetResourceById('a'));
    expect(stored!['currentBalance'], 1);
  });

  testWidgets('bank wallets get their bankKey and logo once per device', (tester) async {
    final container = await _setup(tester);
    final store = container.read(resourceProvider.notifier);
    // 603799 = melli
    await tester.runAsync(() async {
      await idbUpdateResource(_wallet('b', extra: {'type': 'bank', 'cardNumber': '6037991234567890'}));
      await store.getResourceList();
    });
    var wallet = container.read(resourceProvider).resourceList.single;
    expect(wallet['bankKey'], findBankByCardNumber('6037991234567890')!['key']);
    expect(wallet['icon'], 'banks/melli');
    expect(wallet['color'], bankLogoColor);

    // the user picks another icon afterwards: it stays
    await tester.runAsync(() async {
      await store.editResource({...wallet, 'icon': 'wallet'});
      await store.getResourceList();
    });
    wallet = container.read(resourceProvider).resourceList.single;
    expect(wallet['icon'], 'wallet');
    expect(localStorage.getItem('bank-logo-migrated-resource-ids'), '["b"]');
  });

  testWidgets('sorting: custom by index, balance in the main currency', (tester) async {
    final container = await _setup(tester);
    final store = container.read(resourceProvider.notifier);
    store.state = store.state.copyWith(resourceList: [
      _wallet('a', balance: 100, index: 2),
      {..._wallet('b', balance: 1, index: 0), 'currency': 'دلار'},
      _wallet('c', balance: 50, index: 1),
    ]);
    expect(container.read(sortedResourcesProvider).map((r) => r['id']), ['b', 'c', 'a']);
    expect(container.read(totalBalanceProvider), {'تومان': 150, 'دلار': 1});
    expect(container.read(currencyGroupsProvider).first.currency, 'تومان');

    store.setSortMode('balance');
    expect(localStorage.getItem('resource-sort-mode'), 'balance');
    // 1 dollar is more than 100 toman
    expect(container.read(sortedResourcesProvider).map((r) => r['id']), ['b', 'a', 'c']);

    container.read(userProvider.notifier).setDefaults('resource', 'c');
    expect(container.read(defaultResourceProvider)!['id'], 'c');
  });

  testWidgets('wallet balances are derived: migrate once, then correct drift', (tester) async {
    await _setup(tester);
    await tester.runAsync(() async {
      await idbUpdateResource(_wallet('a', balance: 900)); // no openingBalance yet
      await idbUpdateResource(_wallet('b', balance: 999, opening: 100)); // drifted
      await idbPutMany('transactions', [
        {'id': 't1', 'type': 'income', 'amount': 500, 'resource': 'a', 'date': '1403/1/1'},
        {'id': 't2', 'type': 'expense', 'amount': 30, 'resource': 'b', 'date': '1403/1/1'},
      ]);
    });

    var result = await tester.runAsync(() => idbRebuildWalletBalances());
    expect(result!.migrated, 0);
    expect(result.corrected, 1);
    expect((await tester.runAsync(() => idbGetResourceById('b')))!['currentBalance'], 70);
    expect((await tester.runAsync(() => idbGetResourceById('a')))!.containsKey('openingBalance'), isFalse);

    result = await tester.runAsync(() => idbRebuildWalletBalances(allowMigration: true));
    expect(result!.migrated, 1);
    final a = await tester.runAsync(() => idbGetResourceById('a'));
    expect(a!['openingBalance'], 400);
    expect(a['currentBalance'], 900);
  });
}
