import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/components/view_component/dashboard/widgets/my_budgets.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/modules/event_bus/event_bus.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/stores/budget_filter/budget_filter_notifier.dart';
import 'package:poolato/stores/budgets/budget_notifier.dart';
import 'package:poolato/stores/category/category_notifier.dart';
import 'package:poolato/stores/resource/resource_notifier.dart';
import 'package:poolato/stores/transaction/transaction_notifier.dart';
import 'package:poolato/theme/app_theme.dart';
import 'package:poolato/views/budget/budget_view.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

bool _fontsLoaded = false;

Map<String, dynamic> _tx(String id, String date, num amount,
        {String category = 'food', String? parentId, String currency = 'تومان', String type = 'expense'}) =>
    {
      'id': id,
      'type': type,
      'date': date,
      'amount': amount,
      'resource': {'id': 'a', 'currency': currency},
      'category': {'id': category, 'parentId': ?parentId},
    };

Map<String, dynamic> _budget(String id, String category, Object amount,
        {String currency = 'تومان', String from = '1405/1/1', String to = '1405/1/31', int index = 0, String? parentId}) =>
    {
      'id': id,
      'category': {'id': category, 'name': category, 'parentId': ?parentId},
      'amount': amount,
      'currency': currency,
      'type': 'expense',
      'date': {'from': from, 'to': to},
      'index': index,
    };

Future<ProviderContainer> _setup(WidgetTester tester, {Map<String, Object> prefs = const {}}) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async => null,
  );
  SharedPreferences.setMockInitialValues(prefs);
  LocalStorage.resetForTesting();
  await LocalStorage.init();
  setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()));
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.runAsync(() async {
    await dbPromise.putRecords('resources', [
      {'id': 'a', 'name': 'wa', 'currentBalance': 5000, 'openingBalance': 5000, 'currency': 'تومان', 'type': 'cash', 'icon': 'wallet', 'color': 'blue', 'index': 0, 'lastModified': 1},
    ]);
    await dbPromise.putRecords('categories', [
      {'id': 'food', 'name': 'خوراک', 'type': 'expense', 'icon': 'cart', 'color': 'blue', 'index': 0, 'lastModified': 1},
      {'id': 'bread', 'name': 'نان', 'type': 'expense', 'icon': 'cart', 'color': 'inherit', 'parentId': 'food', 'index': 0, 'lastModified': 1},
      {'id': 'fun', 'name': 'تفریح', 'type': 'expense', 'icon': 'cart', 'color': 'red', 'index': 1, 'lastModified': 1},
      {'id': 'car', 'name': 'ماشین', 'type': 'expense', 'icon': 'cart', 'color': 'red', 'index': 2, 'lastModified': 1},
    ]);
    await container.read(resourceProvider.notifier).getResourceList();
    await container.read(categoryProvider.notifier).getCategories();
  });
  return container;
}

void main() {
  group('budget getters', () {
    test('spent: its currency, its dates, a head category with its subs, or every expense', () {
      final transactions = [
        _tx('1', '1405/1/2', 100),
        _tx('2', '1405/1/3', 50, category: 'bread', parentId: 'food'),
        _tx('3', '1405/1/4', 30, category: 'fun'),
        _tx('4', '1405/2/1', 999), // next month
        _tx('5', '1405/1/5', 7, currency: 'دلار'),
        _tx('6', '1405/1/6', 1000, type: 'income', category: 'salary'),
      ];
      expect(populateBudget(_budget('b', 'food', '1,000'), transactions)['spent'], '150');
      expect(populateBudget(_budget('b', 'bread', '1,000', parentId: 'food'), transactions)['spent'], '50');
      expect(populateBudget(_budget('b', 'all', '1,000'), transactions)['spent'], '180');
      expect(populateBudget(_budget('b', 'food', '1', currency: 'دلار'), transactions)['spent'], '7');
    });

    test('in range, sorted by spent share, totals per currency, texts', () {
      final state = BudgetState(budgets: [
        _budget('b1', 'food', '1,000', index: 0),
        _budget('b2', 'fun', '100', index: 1),
        _budget('b3', 'car', '500', from: '1405/2/1', to: '1405/2/31', index: 2),
      ]);
      final transactions = [_tx('1', '1405/1/2', 100), _tx('2', '1405/1/3', 90, category: 'fun')];
      const month = {'from': '1405/1/1', 'to': '1405/1/31'};
      expect(currentMonthBudgetsOf(state, month, transactions).map((b) => b['id']), ['b1', 'b2']);
      final bySpent = currentMonthBudgetsOf(state.copyWith(sortMode: 'spent'), month, transactions);
      expect(bySpent.map((b) => b['id']), ['b2', 'b1']);
      expect(budgetSpendExpression(bySpent.first), '90 از 100 تومان');
      expect(budgetProgress(bySpent.first), 90);

      final totals = budgetTotalsByCurrency([
        _budget('x', 'food', '1,000'),
        _budget('y', 'fun', '5', currency: 'دلار'),
        _budget('z', 'car', '500'),
      ]);
      expect(totals.map((t) => t.currency), ['تومان', 'دلار']);
      expect(totals.first.totalAmount, 1500);
    });

    test('the widget month starts on the filter\'s start day', () {
      // 1405/1/3 with the month starting on the 5th: still the previous month's period
      final period = currentBudgetPeriod(4, now: DateTime(2026, 3, 23)); // 1405/1/3
      expect(period['from'], '1404/12/5');
      expect(currentBudgetPeriod(0, now: DateTime(2026, 3, 23))['from'], '1405/1/1');
    });
  });

  testWidgets('budget filter: a month at a time, persisted', (tester) async {
    final container = await _setup(tester);
    final store = container.read(budgetFilterProvider.notifier);
    store.initializePeriodContexts();
    final from = container.read(budgetFilterProvider).date['from'];
    expect(from, endsWith('/1'));
    store.shiftMonthly('previous');
    store.shiftWeekly('next'); // monthly only: nothing happens
    final shifted = container.read(budgetFilterProvider).date['from'];
    expect(shifted, isNot(from));
    final stored = jsonDecode(LocalStorage.instance.getItem('budgetFilter')!) as Map;
    expect(((stored['budgetFilter'] as Map)['date'] as Map)['from'], shifted);
  });

  testWidgets('budget store: add, duplicate refused, free users get two, delete; the limit notification', (tester) async {
    final container = await _setup(tester);
    final filter = container.read(budgetFilterProvider.notifier)..initializePeriodContexts();
    final period = container.read(budgetFilterProvider).date;
    final store = container.read(budgetProvider.notifier);
    final categories = container.read(categoryProvider).categoryMap;
    Object? published;
    final sub = eventBus.subscribeOn(AppEvents.premiumPurchase, (m) => published = m);
    addTearDown(sub.unsubscribe);
    final notifications = <String>[];
    BudgetNotifier.createNotification = (ref, {required title, required body}) => notifications.add('$title|$body');
    addTearDown(() => BudgetNotifier.createNotification = null);

    Map<String, dynamic> input(String category, String amount) =>
        {'category': categories[category], 'type': 'expense', 'amount': amount, 'currency': 'تومان', 'date': period};

    await tester.runAsync(() async {
      await store.addBudget(input('food', '1,000'));
      await expectLater(store.addBudget(input('food', '2,000')), throwsA(anything));
      await store.addBudget(input('fun', '500'));
      await expectLater(store.addBudget(input('car', '500')), throwsA(isA<PremiumPurchaseError>()));
    });
    expect(published, 'budget');
    final current = container.read(currentMonthBudgetsProvider);
    expect(current.map((b) => (b['category'] as Map)['id']), ['food', 'fun']);
    expect(current.map((b) => b['index']), [0, 1]);

    // 75% of the food budget: the 70% warning
    await tester.runAsync(() async {
      await container.read(transactionProvider.notifier).addTransaction({
        'type': 'expense',
        'amount': '750',
        'resource': {'id': 'a'},
        'category': categories['bread'],
        'date': period['from'],
        'description': '',
      });
    });
    container.read(budgetProvider.notifier).checkForBudgetLimit({'category': 'bread', 'date': period['from']});
    expect(notifications.last, contains('🟠'));
    expect(container.read(currentMonthBudgetsProvider).first['spent'], '750');

    await tester.runAsync(() => store.deleteBudget(container.read(currentMonthBudgetsProvider).last));
    expect(container.read(currentMonthBudgetsProvider).map((b) => (b['category'] as Map)['id']), ['food']);
    filter.shiftMonthly('next');
    expect(container.read(currentMonthBudgetsProvider), isEmpty);
  });

  testWidgets('budget page: summary, a budget card, and the empty month', (tester) async {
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

    final container = await _setup(tester);
    container.read(budgetFilterProvider.notifier).initializePeriodContexts();
    final period = container.read(budgetFilterProvider).date;
    final categories = container.read(categoryProvider).categoryMap;
    await tester.runAsync(() => container.read(budgetProvider.notifier).addBudget(
          {'category': categories['food'], 'type': 'expense', 'amount': '2,000', 'currency': 'تومان', 'date': period},
        ));

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: ToastificationWrapper(
        child: MaterialApp(
          theme: buildPoolatoTheme(isDark: false, palette: 'spring'),
          home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: BudgetView())),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('بودجه‌بندی'), findsOneWidget);
    expect(find.byKey(const ValueKey('budget-total')), findsOneWidget);
    // the total and the remaining tile
    expect(find.text('2,000'), findsNWidgets(2));
    expect(find.byKey(const ValueKey('budget-tile-remaining')), findsOneWidget);
    expect(find.textContaining('خوراک'), findsOneWidget);
    expect(find.text('0 از 2,000 تومان'), findsOneWidget);
    expect(find.text('افزودن بودجه جدید'), findsOneWidget);
    expect(find.text('کپی کن'), findsNothing);

    // the next month has none
    container.read(budgetFilterProvider.notifier).shiftMonthly('next');
    await tester.pumpAndSettle();
    expect(find.text('کپی کن'), findsOneWidget);
    expect(find.textContaining('خوراک'), findsNothing);
  });

  testWidgets('my budgets widget: the current month\'s budgets', (tester) async {
    final container = await _setup(tester);
    final period = currentBudgetPeriod(0);
    final categories = container.read(categoryProvider).categoryMap;
    container.read(budgetFilterProvider.notifier).initializePeriodContexts();
    await tester.runAsync(() => container.read(budgetProvider.notifier).addBudget(
          {'category': categories['fun'], 'type': 'expense', 'amount': '300', 'currency': 'تومان', 'date': period},
        ));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildPoolatoTheme(isDark: false, palette: 'spring'),
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: MyBudgetsWidget())),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('تفریح'), findsOneWidget);
    expect(find.text('0 از 300 تومان'), findsOneWidget);
  });
}
