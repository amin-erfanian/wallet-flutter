import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/components/view_component/transactions/filter/periodic_filter_component.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/stores/category/category_notifier.dart';
import 'package:poolato/stores/filter/filter_notifier.dart';
import 'package:poolato/stores/resource/resource_notifier.dart';
import 'package:poolato/stores/transaction/transaction_filter_getters.dart';
import 'package:poolato/stores/transaction/transaction_notifier.dart';
import 'package:poolato/theme/app_theme.dart';
import 'package:poolato/utilities/jalaali_calculations.dart';
import 'package:poolato/utilities/number_to_persian_ordinal.dart';
import 'package:poolato/utilities/transaction_balance_utilities.dart';
import 'package:poolato/views/tools/import_tx/import_tx.dart';
import 'package:poolato/views/transactions/transactions_view.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

bool _fontsLoaded = false;

Future<ProviderContainer> _container(WidgetTester? tester, [Map<String, Object> prefs = const {}]) async {
  // without it the secure storage read never answers in a widget test
  tester?.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async => null,
  );
  SharedPreferences.setMockInitialValues(prefs);
  LocalStorage.resetForTesting();
  await LocalStorage.init();
  setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()));
  final container = ProviderContainer();
  addTearDown(container.dispose);
  return container;
}

Map<String, dynamic> _tx(String id, String date, num amount,
        {String type = 'expense', String resource = 'a', String category = 'food', String createdAt = '2026-01-01'}) =>
    {
      'id': id,
      'type': type,
      'date': date,
      'amount': amount,
      'createdAt': createdAt,
      'resource': {'id': resource, 'currency': 'تومان', 'name': 'w$resource'},
      'category': {'id': category, 'name': category, 'color': 'blue', 'icon': 'cart'},
    };

FilterState _filterState({
  List<Object?> resourceIds = const ['a'],
  List<Object?> categoryIds = const ['food'],
  List<Object?> types = const ['income', 'expense', 'transfer'],
  String from = '1405/1/1',
  String to = '1405/1/31',
  String periodKey = 'monthly',
}) {
  final data = initialFilterState();
  data['filter'] = {
    ...(data['filter'] as Map<String, dynamic>),
    'resourceIds': resourceIds,
    'categoryIds': categoryIds,
    'types': types,
    'date': {'from': from, 'to': to},
    'periodType': {...monthlyPeriodType(), 'key': periodKey},
  };
  return FilterState(data);
}

void main() {
  test('Persian ordinals like the JS helper', () {
    expect(numberToPersianOrdinal(1), 'اول');
    expect(numberToPersianOrdinal('21'), 'بیست و یکم');
    expect(numberToPersianOrdinal(30), 'سی‌ام');
    expect(numberToPersianOrdinal(31), 'سی‌ و یکم');
  });

  test('filterTransactions: wallets, categories (and transfers), types, dates; contacts always pass', () {
    final contactTx = {..._tx('c', '1405/1/5', 10), 'resourceType': 'contact', 'resource': {'id': 'k', 'phone': '0912'}};
    final transfer = {..._tx('t', '1405/1/6', 10, type: 'transfer'), 'category': {'id': 'transfer'}};
    final list = [
      _tx('1', '1405/1/2', 100),
      _tx('2', '1405/1/3', 100, resource: 'b'), // wallet not checked
      _tx('3', '1405/1/4', 100, category: 'fun'), // category not checked
      _tx('4', '1405/2/1', 100), // after the range
      _tx('5', '1405/1/4', 100, type: 'income'),
      contactTx,
      transfer,
    ];
    expect(filterTransactions(list, _filterState()).map((t) => t['id']), ['1', '5', 'c', 't']);
    expect(filterTransactions(list, _filterState(types: ['expense'])).map((t) => t['id']), ['1', 'c']);
    // a transfer with a contact passes with its own item, not as a transfer
    final given = {
      ..._tx('g', '1405/1/7', 10, type: 'transfer'),
      'category': {'id': 'transfer'},
      'destination': {'id': 'k', 'phone': '0912'},
    };
    expect(filterTransactions([given], _filterState()), isEmpty);
    expect(filterTransactions([given], _filterState(categoryIds: ['transfer-to-contact'])).single['id'], 'g');
    // fromStart: any date
    expect(filterTransactions(list, _filterState(periodKey: 'fromStart')).map((t) => t['id']), ['1', '4', '5', 'c', 't']);
    // no date yet: nothing
    expect(filterTransactions(list, _filterState(from: '')), isEmpty);
  });

  test('grouping by day, and transfer balance changes', () {
    final list = [
      _tx('1', '1405/01/02', 100, createdAt: '2026-01-01T10'),
      _tx('2', '1405/1/2', 50, type: 'income', createdAt: '2026-01-01T12'),
      _tx('3', '1405/1/5', 30),
    ];
    final groups = groupTransactionsByDate(list);
    expect(groups.map((g) => g.date), ['1405/1/5', '1405/1/2']);
    expect(groups[1].transactions.map((t) => t['id']), ['2', '1']);
    expect(groups[1].income, 50);
    expect(groups[1].expense, 100);

    final walletToContact = {
      'type': 'transfer',
      'amount': 1000,
      'resource': {'id': 'a', 'currency': 'تومان'},
      'destination': {'id': 'k', 'phone': '0912'},
      'hasCommission': true,
      'commissionAmount': '1,100',
    };
    expect(getTransferBalanceChange(walletToContact), -2100);
    expect(getTransferBalanceChange({...walletToContact, 'destinationType': 'wallet', 'hasCommission': false}), 0);
    final balances = currencyBalancesOf([...list, walletToContact]);
    expect(balances.single.currency, 'تومان');
    expect(balances.single.income, 50);
    expect(balances.single.expense, 130 + 2100);
  });

  test('period indication texts', () {
    String? of(String key, String from, String to, {String title = ''}) => periodDateIndication({
          'periodType': {'key': key, 'title': title},
          'date': {'from': from, 'to': to},
        });
    expect(of('monthly', '1405/1/1', '1405/1/31'), 'فروردین 1405');
    expect(of('monthly', '1405/1/25', '1405/2/24'), '25 فروردین - 24 اردیبهشت');
    expect(of('yearly', '1405/1/1', '1405/12/29'), 'سال 1405');
    expect(of('last7Days', '1405/1/1', '1405/1/7', title: '7 روز گذشته'), '7 روز گذشته');
    expect(of('fromStart', '1300/01/01', '1405/1/7'), 'همه تراکنش‌ها');
    expect(of('customPeriod', '1405/1/1', '1405/1/7'), '1405/1/1 - 1405/1/7');
    expect(of('monthly', '', ''), isNull);
  });

  testWidgets('filter store: dates, shifting months, persistence, version reset, wallet sync', (tester) async {
    var container = await _container(tester);
    final store = container.read(filterProvider.notifier);
    store.ensureDates();
    final today = getCurrentJalaaliDateTime().split('/');
    expect(container.read(filterProvider).date['from'], '${today[0]}/${today[1]}/1');

    store.shiftMonthly('previous');
    final shifted = container.read(filterProvider).date['from'];
    expect(shifted, isNot('${today[0]}/${today[1]}/1'));

    store.syncWithResources([
      {'id': 'a'},
      {'id': 'b', 'isDeleted': true},
    ]);
    expect(container.read(filterProvider).resourceIds, ['a', 'b']);
    // unchecked by the user, a known wallet stays unchecked
    store.patchFilter({'resourceIds': ['a']});
    store.syncWithResources([
      {'id': 'a'},
      {'id': 'b'},
      {'id': 'c'},
    ]);
    expect(container.read(filterProvider).resourceIds, ['a', 'c']);

    // persisted like pinia-plugin-persistedstate
    final stored = jsonDecode(LocalStorage.instance.getItem('filter')!) as Map;
    expect((stored['filter'] as Map)['date'], {'from': shifted, 'to': container.read(filterProvider).date['to']});

    // another version starts over
    container = await _container(tester, {
      'filter': jsonEncode({...stored, 'version': 2}),
    });
    expect(container.read(filterProvider).date['from'], '');

    container.read(filterProvider.notifier).switchPeriodType({
      'key': 'yearly',
      'title': 'سالانه',
      'startDay': {'label': '', 'value': 0},
      'canMoveSelection': true,
    });
    expect(container.read(filterProvider).date['from'], '${today[0]}/1/1');
  });

  test('import rows: resolved wallets and contacts, and the reasons a row is refused', () {
    final resources = [
      {'id': 'a', 'name': 'ملت', 'currency': 'تومان'},
      {'id': 'b', 'name': 'نقد', 'currency': 'تومان'},
    ];
    final contacts = [
      {'id': 'k', 'name': 'علی'},
    ];
    final rows = checkImportRows([
      {'row': 1, 'date': '1405/01/02', 'type': 'هزینه', 'category': 'خوراک', 'amount': '1,200', 'resource': 'ملت'},
      {'row': 2, 'date': '1405/1/2', 'type': '', 'category': '', 'amount': 500, 'resource': ' ملت ', 'destination': 'نقد'},
      {'row': 3, 'date': '1405/13/2', 'type': 'خرید', 'category': 'خوراک', 'amount': '-5', 'resource': 'پاسارگاد'},
      {'row': 4, 'date': '1405/1/3', 'type': 'درآمد', 'category': 'طلب', 'amount': 10, 'resource': 'علی'},
    ], resources: resources, contacts: contacts);

    expect(rows[0]['cause'], isEmpty);
    expect(rows[0]['amount'], 1200);
    expect(rows[0]['type'], 'expense');
    expect((rows[0]['resource'] as Map)['id'], 'a');
    expect(rows[0]['currency'], 'تومان');

    // a wallet on both sides is a transfer whatever the type column says
    expect(rows[1]['cause'], isEmpty);
    expect(rows[1]['type'], 'transfer');
    expect((rows[1]['category'] as Map)['id'], 'transfer');

    expect(rows[2]['cause'], containsAll(['amount_non_positive', 'resource_not_found', 'date_invalid', 'type_invalid']));

    // a contact alone needs a currency
    expect(rows[3]['cause'], contains('currency_required'));
    expect((rows[3]['resource'] as Map)['type'], 'contact');
  });

  testWidgets('transactions page: statistics totals and categories, then the list by day', (tester) async {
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

    final container = await _container(tester);
    final today = getCurrentJalaaliDateTime();
    await tester.runAsync(() async {
      await dbPromise.putRecords('resources', [
        {'id': 'a', 'name': 'wa', 'currentBalance': 5000, 'openingBalance': 5000, 'currency': 'تومان', 'type': 'cash', 'icon': 'wallet', 'color': 'blue', 'index': 0, 'lastModified': 1},
      ]);
      await dbPromise.putRecords('categories', [
        {'id': 'food', 'name': 'خوراک', 'type': 'expense', 'icon': 'cart', 'color': 'blue', 'index': 0, 'lastModified': 1},
        {'id': 'salary', 'name': 'حقوق', 'type': 'income', 'icon': 'wallet', 'color': 'green', 'index': 1, 'lastModified': 1},
      ]);
      await container.read(resourceProvider.notifier).getResourceList();
      await container.read(categoryProvider.notifier).getCategories();
      final filter = container.read(filterProvider.notifier);
      filter.syncWithResources(container.read(resourceProvider).allResources);
      filter.syncWithCategories(container.read(categoryProvider).categories);
      final store = container.read(transactionProvider.notifier);
      final categories = container.read(categoryProvider).categoryMap;
      await store.addTransaction({
        'type': 'expense',
        'amount': '1200',
        'resource': {'id': 'a'},
        'category': categories['food'],
        'date': today,
        'description': 'ناهار',
      });
      await store.addTransaction({
        'type': 'income',
        'amount': '3000',
        'resource': {'id': 'a'},
        'category': categories['salary'],
        'date': today,
        'description': '',
      });
    });

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: ToastificationWrapper(
        child: MaterialApp(
          theme: buildPoolatoTheme(isDark: false, palette: 'spring'),
          home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: TransactionsView())),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('2 تراکنش'), findsOneWidget);
    expect(find.byKey(const ValueKey('filters-active')), findsNothing);
    expect(find.textContaining('3,000'), findsWidgets);
    expect(find.textContaining('1,800'), findsOneWidget); // remaining
    expect(find.byKey(const ValueKey('stat-category-خوراک')), findsOneWidget);
    expect(find.byKey(const ValueKey('chart-data')), findsOneWidget);

    // the select opens under its field and switches the chart to the income
    final select = find.byKey(const ValueKey('category-chart-type'));
    await tester.tap(select);
    await tester.pumpAndSettle();
    final option = find.text('درآمدها');
    expect(tester.getCenter(option).dx, closeTo(tester.getCenter(select).dx, 60));
    expect(tester.getTopLeft(option).dy, greaterThanOrEqualTo(tester.getBottomLeft(select).dy));
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stat-category-حقوق')), findsOneWidget);
    expect(find.byKey(const ValueKey('stat-category-خوراک')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('display-list')));
    await tester.pumpAndSettle();
    expect(find.text('ناهار'), findsOneWidget);
    expect(find.textContaining('1,800'), findsWidgets); // the day's balance

    // unchecking the expense type hides one: the filter icon turns on
    container.read(filterProvider.notifier).patchFilter({'types': ['income', 'transfer']});
    await tester.pumpAndSettle();
    expect(find.text('1 تراکنش'), findsOneWidget);
    expect(find.byKey(const ValueKey('filters-active')), findsOneWidget);
  });
}
