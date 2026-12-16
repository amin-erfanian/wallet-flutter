import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/constants/adjustment_categories.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/index_db/transactions.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/schemas/transaction_schema.dart';
import 'package:poolato/stores/resource/resource_notifier.dart';
import 'package:poolato/stores/transaction/transaction_notifier.dart';
import 'package:poolato/utilities/jalaali_calculations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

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
  return container;
}

Future<void> _drainToasts(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
}

Rec _wallet(String id, {num balance = 0, String currency = 'تومان'}) => {
      'id': id,
      'name': 'w$id',
      'currentBalance': balance,
      'openingBalance': balance,
      'currency': currency,
      'type': 'cash',
      'icon': 'wallet',
      'color': 'blue',
      'index': 0,
      'lastModified': 1,
    };

Future<void> _seedWallets(WidgetTester tester, ProviderContainer container, List<Rec> wallets) async {
  await tester.runAsync(() async {
    await dbPromise.putRecords('resources', wallets);
    await dbPromise.putRecords('categories', [
      {'id': 'cat1', 'name': 'خرید', 'type': 'expense', 'icon': 'cart', 'lastModified': 1},
    ]);
    await container.read(resourceProvider.notifier).getResourceList();
  });
}

num? _balance(ProviderContainer container, String id) => container
    .read(resourceProvider)
    .resourceList
    .firstWhere((r) => r['id'] == id)['currentBalance'] as num?;

Rec _expense(String walletId, Object amount, {Map<String, dynamic> extra = const {}}) => {
      'type': 'expense',
      'amount': amount,
      'category': {'id': 'cat1'},
      'resource': {'id': walletId},
      'currency': 'تومان',
      'date': getCurrentJalaaliDateTime(),
      'hasCommission': false,
      'commissionAmount': '',
      ...extra,
    };

void main() {
  testWidgets('add / edit / delete move the wallet balance', (tester) async {
    final container = await _setup(tester);
    await _seedWallets(tester, container, [_wallet('a', balance: 1000)]);
    final store = container.read(transactionProvider.notifier);

    Rec? added;
    await tester.runAsync(() async => added = await store.addTransaction(_expense('a', '300')));
    expect(_balance(container, 'a'), 700);
    expect(container.read(transactionProvider).transactionList, hasLength(1));
    expect(added?['amount'], 300);

    await tester.runAsync(() async {
      await store.editTransaction({...added!, 'type': 'income', 'amount': '1,200'}, added);
    });
    expect(_balance(container, 'a'), 2200);
    expect(container.read(transactionProvider).transactionList.single['amount'], 1200);

    await tester.runAsync(() async {
      await store.deleteTransaction(container.read(transactionProvider).transactionList.single);
    });
    expect(_balance(container, 'a'), 1000);
    expect(container.read(transactionProvider).transactionList, isEmpty);

    // the deleted one stays in the DB (soft delete), and a reload hides it
    final stored = await tester.runAsync(idbGetTransactions);
    expect(stored, hasLength(1));
    expect(stored!.single['isDeleted'], true);
    await tester.runAsync(store.getTransactionList);
    expect(container.read(transactionProvider).transactionList, isEmpty);
  });

  testWidgets('expense commission is paid by the wallet', (tester) async {
    final container = await _setup(tester);
    await _seedWallets(tester, container, [_wallet('a', balance: 1000)]);
    await tester.runAsync(() async {
      await container
          .read(transactionProvider.notifier)
          .addTransaction(_expense('a', 100, extra: {'hasCommission': true, 'commissionAmount': '10'}));
    });
    expect(_balance(container, 'a'), 890);
  });

  testWidgets('transfer moves amount + commission; edit and delete undo it', (tester) async {
    final container = await _setup(tester);
    await _seedWallets(tester, container, [_wallet('a', balance: 1000), _wallet('b', balance: 50)]);
    final store = container.read(transactionProvider.notifier);

    Rec? transfer;
    await tester.runAsync(() async {
      transfer = await store.makeTransfer({
        'type': 'transfer',
        'amount': '200',
        'resource': {'id': 'a'},
        'destination': {'id': 'b'},
        'date': getCurrentJalaaliDateTime(),
        'hasCommission': true,
        'commissionAmount': '5',
      });
    });
    expect(transfer?['category'], isNot(isNull));
    expect(_balance(container, 'a'), 795);
    expect(_balance(container, 'b'), 250);

    await tester.runAsync(() async {
      await store.editTransfer({...transfer!, 'amount': '100', 'hasCommission': false, 'commissionAmount': ''}, transfer);
    });
    expect(_balance(container, 'a'), 900);
    expect(_balance(container, 'b'), 150);

    await tester.runAsync(() async {
      await store.deleteTransfer(container.read(transactionProvider).transactionList.single);
    });
    expect(_balance(container, 'a'), 1000);
    expect(_balance(container, 'b'), 50);
  });

  testWidgets('transfer refuses the same wallet and mixed currencies', (tester) async {
    final container = await _setup(tester);
    await _seedWallets(tester, container, [_wallet('a', balance: 1000), _wallet('d', currency: 'دلار')]);
    final store = container.read(transactionProvider.notifier);

    Future<String?> transferError(String destination) async {
      String? message;
      await tester.runAsync(() async {
        try {
          await store.makeTransfer({
            'type': 'transfer',
            'amount': '10',
            'resource': {'id': 'a'},
            'destination': {'id': destination},
            'date': getCurrentJalaaliDateTime(),
          });
        } on TransactionError catch (e) {
          message = e.message;
        }
      });
      return message;
    }

    expect(await transferError('a'), 'مبدا و مقصد نمی‌توانند یکی باشند');
    expect(await transferError('d'), 'واحد پولی مبدا و مقصد یکی نیست');
    expect(_balance(container, 'a'), 1000);
    await _drainToasts(tester);
  });

  testWidgets('balance adjustment records the difference', (tester) async {
    final container = await _setup(tester);
    await _seedWallets(tester, container, [_wallet('a', balance: 1000)]);
    final store = container.read(transactionProvider.notifier);

    Rec? adjustment;
    await tester.runAsync(() async => adjustment = await store.addBalanceAdjustment(resourceId: 'a', balance: '750'));
    expect(adjustment?['type'], 'expense');
    expect(adjustment?['amount'], 250);
    expect(adjustment?['description'], ADJUSTMENT_CATEGORY_NAME);
    expect(_balance(container, 'a'), 750);

    await tester.runAsync(() async => adjustment = await store.addBalanceAdjustment(resourceId: 'a', balance: '750'));
    expect(adjustment, isNull);
  });

  testWidgets('schema and commission errors are thrown with their messages', (tester) async {
    final container = await _setup(tester);
    await _seedWallets(tester, container, [_wallet('a', balance: 1000)]);
    final store = container.read(transactionProvider.notifier);

    Future<Object?> addError(Rec transaction) async {
      Object? error;
      await tester.runAsync(() async {
        try {
          await store.addTransaction(transaction);
        } catch (e) {
          error = e;
        }
      });
      return error;
    }

    final zero = await addError(_expense('a', '0'));
    expect(zero, isA<SchemaValidationError>());
    expect((zero as SchemaValidationError).message, 'مبلغ تراکنش نمی‌تواند صفر باشد.');

    final noCategory = await addError({..._expense('a', '5'), 'category': null});
    expect((noCategory as SchemaValidationError).message, 'انتخاب دسته‌بندی الزامیست.');

    final commission = await addError(_expense('a', '5', extra: {'hasCommission': true, 'commissionAmount': '0'}));
    expect('$commission', contains('کارمزد نمیتواند صفر باشد'));

    expect(_balance(container, 'a'), 1000);
    expect(container.read(transactionProvider).transactionList, isEmpty);
    await _drainToasts(tester);
  });

  testWidgets('category edition updates the listed transactions', (tester) async {
    final container = await _setup(tester);
    await _seedWallets(tester, container, [_wallet('a', balance: 1000)]);
    final store = container.read(transactionProvider.notifier);
    await tester.runAsync(() async => store.addTransaction(_expense('a', '1')));

    store.updateTransactionsOnCategoryEdition({'id': 'cat1', 'name': 'خوراک'});
    expect((container.read(transactionProvider).transactionList.single['category'] as Map)['name'], 'خوراک');
  });
}
