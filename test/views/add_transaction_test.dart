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
import 'package:poolato/utilities/transaction_currency_utilities.dart';
import 'package:poolato/utilities/transfer_fee_utilities.dart';
import 'package:poolato/views/add_transaction/add_transaction_view.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

bool _fontsLoaded = false;
Map<String, dynamic>? _result;
Map<String, dynamic>? _saved;

Future<ProviderContainer> _mount(
  WidgetTester tester, {
  Map<String, dynamic>? prefill,
  String? forceCurrency,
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
      {..._wallet('c', 100, 2), 'currency': 'دلار'},
    ]);
    await dbPromise.putRecords('categories', [
      {'id': 'cat1', 'name': 'خوراک', 'type': 'expense', 'icon': 'cart', 'color': 'blue', 'index': 0, 'lastModified': 1},
      {'id': 'cat2', 'name': 'حقوق', 'type': 'income', 'icon': 'wallet', 'color': 'blue', 'index': 1, 'lastModified': 1},
    ]);
    await container.read(resourceProvider.notifier).getResourceList();
    await container.read(categoryProvider.notifier).getCategories();
  });

  _result = null;
  _saved = null;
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
                  onPressed: () async => _result = await showAddTransaction(
                    context,
                    prefill: prefill,
                    forceCurrency: forceCurrency,
                    onTransactionAdded: (_, saved) => _saved = saved,
                  ),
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

Future<void> _pick(WidgetTester tester, String field, String item) async {
  await tester.tap(find.byKey(ValueKey('field-$field')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(item)));
  await tester.pumpAndSettle();
}

Future<void> _submit(WidgetTester tester) async {
  await tester.runAsync(() async {
    await tester.tap(find.byKey(const ValueKey('add-transaction-submit')));
    // the save (and the 800ms tick before closing) run on the real clock
    await Future<void>.delayed(const Duration(milliseconds: 1300));
  });
  await tester.pumpAndSettle();
}

void main() {
  test('transfer fees', () {
    expect(calculateTransferFee('card', 500000), 1100);
    expect(calculateTransferFee('card', 2000000), 1450);
    expect(calculateTransferFee('card', 100000000), 6000);
    expect(calculateTransferFee('card', 20000000, 'ریال'), 14500);
    expect(calculateTransferFee('paya', 1000000), 400);
    // capped at 12,000 since 1.24.8 (was 1,200)
    expect(calculateTransferFee('paya', 200000000), 12000);
    expect(calculateTransferFee('paya', 900000000), 12000);
    expect(calculateTransferFee('satna', 300000000), 50000);
    expect(calculateTransferFee('pol', 10000000), 2000);
    expect(calculateTransferFee('card', 1000, 'دلار'), 0);
  });

  testWidgets('add an expense: amount, wallet and category, then save', (tester) async {
    final container = await _mount(tester);
    expect(find.text('افزودن تراکنش'), findsWidgets);

    // the add button waits for an amount, a wallet and a category
    await tester.enterText(find.byKey(const ValueKey('input-amount')), '۲۵۰۰');
    await tester.pump();
    expect(find.text('2,500'), findsOneWidget);
    // a leading zero is refused, the amount stays
    await tester.enterText(find.byKey(const ValueKey('input-amount')), '02500');
    await tester.pump();
    expect(find.text('2,500'), findsOneWidget);

    await _pick(tester, 'resource', 'resource-item-a');
    expect(find.text('wa'), findsOneWidget);
    expect(find.text('تومان'), findsOneWidget);

    await _pick(tester, 'category', 'category-pick-cat1');
    expect(find.text('خوراک'), findsWidgets);

    await _submit(tester);
    expect(_result?['amount'], '2,500');
    expect(_result?['type'], 'expense');
    expect(find.text('افزودن تراکنش'), findsNothing);
    expect(_balance(container, 'a'), 4997500);
    expect(container.read(transactionProvider).transactionList, hasLength(1));
  });

  testWidgets('a transfer with the card commission', (tester) async {
    final container = await _mount(tester);

    await tester.tap(find.text('انتقال'));
    await tester.pumpAndSettle();
    expect(find.text('به حساب'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('input-amount')), '2000000');
    await tester.pump();
    await _pick(tester, 'resource', 'resource-item-a');
    await _pick(tester, 'destination', 'resource-item-b');

    await tester.tap(find.byKey(const ValueKey('has-commission')));
    await tester.pumpAndSettle();
    // card to card for 2 million: 1,100 + 350
    expect(find.text('1,450'), findsOneWidget);
    expect(find.text('کارت به کارت'), findsOneWidget);

    // another transfer type recalculates it
    await _pick(tester, 'commission-type', 'commission-type-pol');
    expect(find.text('پل'), findsOneWidget);
    expect(find.text('800'), findsOneWidget);

    await _submit(tester);
    expect(_result?['type'], 'transfer');
    expect(_balance(container, 'a'), 5000000 - 2000000 - 800);
    expect(_balance(container, 'b'), 2000000);
  });

  test('wallet currency errors', () {
    final toman = {'id': 'a', 'name': 'wa', 'currency': 'تومان'};
    final contact = {'id': 'k', 'name': 'k', 'phone': '0912'};
    expect(getWalletCurrencyError(toman, null), '');
    expect(getWalletCurrencyError(toman, 'تومان'), '');
    expect(getWalletCurrencyError(contact, 'دلار'), '');
    expect(getWalletCurrencyError(toman, 'دلار'), '«wa» به تومان است؛ این تراکنش باید با کیف پولی به دلار ثبت شود.');
    expect(getTransactionCurrencyError({'resource': contact, 'destination': toman}, 'دلار'), isNotEmpty);
  });

  testWidgets('the wallets transfer opens on the transfer tab and hands back the saved one', (tester) async {
    final container = await _mount(tester, prefill: const {'type': 'transfer'});
    expect(find.text('به حساب'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('input-amount')), '1000');
    await tester.pump();
    await _pick(tester, 'resource', 'resource-item-a');
    await _pick(tester, 'destination', 'resource-item-b');
    await _submit(tester);
    expect(_result?['type'], 'transfer');
    expect(_saved?['id'], isNotNull);
    expect(_balance(container, 'b'), 1000);
  });

  testWidgets('a forced currency picks no wallet and refuses one in another currency', (tester) async {
    final container = await _mount(tester, forceCurrency: 'دلار');
    // shown before a wallet is picked; no default wallet
    expect(find.text('دلار'), findsOneWidget);
    expect(find.text('wa'), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('input-amount')), '10');
    await tester.pump();
    await _pick(tester, 'resource', 'resource-item-a');
    await _pick(tester, 'category', 'category-pick-cat1');
    await _submit(tester);
    // refused: the sheet stays and nothing is saved
    expect(find.text('افزودن تراکنش'), findsWidgets);
    expect(container.read(transactionProvider).transactionList, isEmpty);

    await _pick(tester, 'resource', 'resource-item-c');
    await _submit(tester);
    expect(_result?['currency'], 'دلار');
    expect(_balance(container, 'c'), 90);
    // the refusal toasts close on their own
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('switching the type drops the destination and the category', (tester) async {
    await _mount(tester);
    await _pick(tester, 'category', 'category-pick-cat1');
    expect(find.text('خوراک'), findsWidgets);

    await tester.tap(find.text('درآمد'));
    await tester.pumpAndSettle();
    // an expense category doesn't fit an income; no default is set
    expect(find.text('خوراک'), findsNothing);
    expect(find.text('به حساب'), findsOneWidget);
    expect(find.byKey(const ValueKey('has-commission')), findsNothing);

    await _pick(tester, 'category', 'category-pick-cat2');
    expect(find.text('حقوق'), findsWidgets);
  });
}
