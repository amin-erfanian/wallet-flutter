import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/stores/category/category_notifier.dart';
import 'package:poolato/stores/resource/resource_notifier.dart';
import 'package:poolato/stores/transaction/transaction_notifier.dart';
import 'package:poolato/theme/app_theme.dart';
import 'package:poolato/views/tools/resources/resources.dart';
import 'package:poolato/components/view_component/add_transaction/category_selection.dart';
import 'package:poolato/components/view_component/add_transaction/resource_selection.dart';
import 'package:poolato/components/view_component/tools/resources/transfer.dart';
import 'package:poolato/components/view_component/transactions/edit_transaction/edit_transaction.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

bool _fontsLoaded = false;
Object? _result;

Future<ProviderContainer> _mount(
  WidgetTester tester,
  Future<Object?> Function(BuildContext context, ProviderContainer container) open, {
  Future<void> Function(ProviderContainer container)? setup,
}) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async => null,
  );
  if (!_fontsLoaded) {
    final loader = FontLoader('IranYekan')
      ..addFont(rootBundle.load('assets/fonts/iran-yekan-regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/iran-yekan-bold.ttf'));
    await loader.load();
    _fontsLoaded = true;
  }
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  LocalStorage.resetForTesting();
  await LocalStorage.init();
  setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()));
  final container = ProviderContainer();
  addTearDown(container.dispose);

  await tester.runAsync(() async {
    await dbPromise.putRecords('resources', [
      _wallet('a', 5000000, 0),
      _wallet('b', 0, 1),
    ]);
    await dbPromise.putRecords('categories', [
      {'id': 'cat1', 'name': 'خوراک', 'type': 'expense', 'icon': 'cart', 'color': 'blue', 'index': 0, 'lastModified': 1},
      {'id': 'cat2', 'name': 'حقوق', 'type': 'income', 'icon': 'wallet', 'color': 'blue', 'index': 1, 'lastModified': 1},
    ]);
    await container.read(resourceProvider.notifier).getResourceList();
    await container.read(categoryProvider.notifier).getCategories();
    await setup?.call(container);
  });

  _result = null;
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: ToastificationWrapper(
      child: MaterialApp(
        theme: buildPoolatoTheme(isDark: false, palette: 'spring'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  key: const ValueKey('open'),
                  onPressed: () async => _result = await open(context, container),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
  return container;
}

Map<String, dynamic> _wallet(String id, num balance, int index) => {
      'id': id,
      'name': 'w$id',
      'currentBalance': balance,
      'openingBalance': balance,
      'currency': 'تومان',
      'type': 'cash',
      'icon': 'wallet',
      'color': 'blue',
      'index': index,
      'lastModified': 1,
    };

num? _balance(ProviderContainer container, String id) =>
    container.read(resourceProvider).resourceList.firstWhere((r) => r['id'] == id)['currentBalance'] as num?;

Future<void> _submit(WidgetTester tester, String key) async {
  await tester.runAsync(() async {
    await tester.tap(find.byKey(ValueKey(key)));
    // the save (and the 800ms tick before closing) run on the real clock
    await Future<void>.delayed(const Duration(milliseconds: 1300));
  });
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('transfer: amount, source and destination, card commission', (tester) async {
    final container = await _mount(tester, (context, _) => showTransfer(context));
    expect(find.text('جیب به جیب'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('transfer-amount')), '1000000');
    await tester.pump();
    expect(find.text('1,000,000'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('transfer-resource')));
    await tester.pumpAndSettle();
    expect(find.text('مدیریت کیف پول‌ها'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('selection-item-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('transfer-destination')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('selection-item-b')));
    await tester.pumpAndSettle();
    expect(find.text('wa'), findsOneWidget);
    expect(find.text('wb'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('transfer-has-commission')));
    await tester.pumpAndSettle();
    expect(find.text('1,100'), findsOneWidget);

    await _submit(tester, 'transfer-submit');
    expect(find.text('جیب به جیب'), findsNothing);
    expect(_balance(container, 'a'), 5000000 - 1000000 - 1100);
    expect(_balance(container, 'b'), 1000000);
  });

  testWidgets('edit transfer: change the amount, then delete it', (tester) async {
    final container = await _mount(
      tester,
      (context, container) => showEditTransfer(context, container.read(transactionProvider).transactionList.single),
      setup: (container) async {
        await container.read(transactionProvider.notifier).makeTransfer({
          'type': 'transfer',
          'amount': '200',
          'resource': {'id': 'a'},
          'destination': {'id': 'b'},
          'date': '1405/9/25',
        });
      },
    );
    expect(find.text('انتقال'), findsOneWidget);
    // a saved amount shows as stored
    expect(find.text('200'), findsWidgets);
    expect(_balance(container, 'b'), 200);

    // a tap on the amount clears it
    await tester.tap(find.byKey(const ValueKey('transfer-amount')));
    await tester.pump();
    expect(find.text('0'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('transfer-amount')), '500');
    await tester.pump();
    await _submit(tester, 'transfer-submit');
    expect(_balance(container, 'a'), 5000000 - 500);
    expect(_balance(container, 'b'), 500);

    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    await _submit(tester, 'transfer-delete');
    expect(_balance(container, 'a'), 5000000);
    expect(_balance(container, 'b'), 0);
    expect(container.read(transactionProvider).transactionList, isEmpty);
  });

  testWidgets('selection pages complete with the pick', (tester) async {
    await _mount(tester, (context, _) => showResourceSelection(context));
    expect(find.text('مدیریت کیف پول‌ها'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('selection-item-b')));
    await tester.pumpAndSettle();
    expect((_result as Map?)?['id'], 'b');
  });

  testWidgets('category selection: search, then pick', (tester) async {
    await _mount(tester, (context, _) => showCategorySelection(context, categoryType: 'expense'));
    expect(find.text('خوراک'), findsOneWidget);
    expect(find.text('حقوق'), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('selection-search')), 'x');
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('خوراک'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('selection-search')), 'خور');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const ValueKey('selection-item-cat1')));
    await tester.pumpAndSettle();
    expect((_result as Map?)?['id'], 'cat1');
  });

  testWidgets('edit transaction: amount and type, then delete', (tester) async {
    final container = await _mount(
      tester,
      (context, container) => showEditTransaction(context, container.read(transactionProvider).transactionList.single),
      setup: (container) async {
        await container.read(transactionProvider.notifier).addTransaction({
          'type': 'expense',
          'amount': '1000',
          'category': {'id': 'cat1'},
          'resource': {'id': 'a'},
          'date': '1405/9/25',
        });
      },
    );
    expect(find.text('ویرایش تراکنش'), findsWidgets);
    // the stored number is shown with commas
    expect(find.text('1,000'), findsOneWidget);
    expect(find.text('خوراک'), findsWidgets);
    expect(_balance(container, 'a'), 5000000 - 1000);

    // an income: the expense category goes, none is picked for it
    await tester.tap(find.text('درآمد'));
    await tester.pumpAndSettle();
    expect(find.text('خوراک'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('field-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-pick-cat2')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('input-amount')), '3000');
    await tester.pump();

    await _submit(tester, 'edit-transaction-submit');
    expect(find.text('ویرایش تراکنش'), findsNothing);
    expect(_balance(container, 'a'), 5000000 + 3000);

    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    await _submit(tester, 'edit-transaction-delete');
    expect(_balance(container, 'a'), 5000000);
    expect(container.read(transactionProvider).transactionList, isEmpty);
  });

  testWidgets('a wallet page groups its transactions by day', (tester) async {
    final container = await _mount(
      tester,
      (context, container) => Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => const ResourcePage())),
      setup: (container) async {
        final store = container.read(transactionProvider.notifier);
        Map<String, dynamic> tx(String type, String amount, String category, String date) => {
              'type': type,
              'amount': amount,
              'category': {'id': category},
              'resource': {'id': 'a'},
              'date': date,
            };
        await store.addTransaction(tx('expense', '1000', 'cat1', '1405/9/20'));
        await store.addTransaction(tx('income', '5000', 'cat2', '1405/9/20'));
        await store.addTransaction(tx('expense', '300', 'cat1', '1405/9/24'));
        // another wallet's transaction stays out
        await store.addTransaction({...tx('expense', '7', 'cat1', '1405/9/24'), 'resource': {'id': 'b'}});
        container.read(resourceProvider.notifier).selectResourceById('a');
      },
    );
    // the title, and the wallet in each of its three rows
    expect(find.text('wa'), findsNWidgets(4));
    expect(find.text('آخرین تراکنش‌ها'), findsOneWidget);
    expect(find.text('5,003,700'), findsOneWidget);
    // newest day first; a day shows its balance
    final days = find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('day-1405'));
    expect(days, findsNWidgets(2));
    expect(tester.getTopLeft(find.byKey(const ValueKey('day-1405/9/24'))).dy,
        lessThan(tester.getTopLeft(find.byKey(const ValueKey('day-1405/9/20'))).dy));
    expect(find.textContaining('4,000+'), findsOneWidget);
    expect(find.textContaining('300-'), findsOneWidget);
    expect(find.text('برداشت'), findsNWidgets(2));
    expect(find.text('دریافت'), findsOneWidget);
    expect(container.read(selectedResourceTransactionsProvider), hasLength(3));

    // a transaction opens the edit sheet
    final first = container.read(selectedResourceTransactionsProvider).first;
    await tester.tap(find.byKey(ValueKey('transaction-${first['id']}')));
    await tester.pumpAndSettle();
    expect(find.text('ویرایش تراکنش'), findsWidgets);
  });
}
