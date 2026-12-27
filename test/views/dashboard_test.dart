import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/components/view_component/dashboard/widgets/most_spent_categories.dart';
import 'package:poolato/components/view_component/dashboard/widgets/quick_access.dart';
import 'package:poolato/views/dashboard/widget_settings/quick_access_settings.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/stores/category/category_notifier.dart';
import 'package:poolato/stores/resource/resource_notifier.dart';
import 'package:poolato/stores/transaction/transaction_notifier.dart';
import 'package:poolato/stores/user/user_notifier.dart';
import 'package:poolato/theme/app_theme.dart';
import 'package:poolato/utilities/jalaali_calculations.dart';
import 'package:poolato/views/dashboard/dashboard_settings_view.dart';
import 'package:poolato/views/dashboard/dashboard_view.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

bool _fontsLoaded = false;

Map<String, dynamic> _wallet(String id, num balance, {String currency = 'تومان'}) => {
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

Future<ProviderContainer> _mount(WidgetTester tester, Widget view, {Future<void> Function(ProviderContainer c)? setup}) async {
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
    await dbPromise.putRecords('resources', [_wallet('a', 5000), _wallet('b', 2, currency: 'دلار')]);
    await dbPromise.putRecords('categories', [
      {'id': 'food', 'name': 'خوراک', 'type': 'expense', 'icon': 'cart', 'color': 'blue', 'index': 0, 'lastModified': 1},
      {'id': 'bread', 'name': 'نان', 'type': 'expense', 'icon': 'cart', 'color': 'inherit', 'parentId': 'food', 'index': 0, 'lastModified': 1},
      {'id': 'fun', 'name': 'تفریح', 'type': 'expense', 'icon': 'cart', 'color': 'red', 'index': 1, 'lastModified': 1},
    ]);
    await container.read(resourceProvider.notifier).getResourceList();
    await container.read(categoryProvider.notifier).getCategories();
    await setup?.call(container);
  });

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: ToastificationWrapper(
      child: MaterialApp(
        theme: buildPoolatoTheme(isDark: false, palette: 'spring'),
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: view)),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return container;
}

Map<String, dynamic> _tx(String id, String date, num amount, Map<String, dynamic> category, {String type = 'expense'}) => {
      'id': id,
      'type': type,
      'date': date,
      'amount': amount,
      'category': category,
      'resource': {'id': 'a', 'currency': 'تومان'},
    };

void main() {
  test('most spent: last 30 days of expenses by head category, most first', () {
    final food = {'id': 'food', 'name': 'خوراک', 'color': 'blue'};
    final bread = {'id': 'bread', 'name': 'نان', 'parentId': 'food', 'color': 'inherit'};
    final fun = {'id': 'fun', 'name': 'تفریح', 'color': 'red'};
    // newest first, like sortedTransactionList
    final transactions = [
      _tx('1', '1405/3/20', 100, bread),
      _tx('2', '1405/3/15', 300, fun),
      _tx('3', '1405/3/10', 250, food),
      _tx('4', '1405/3/9', 999, food, type: 'income'),
      _tx('5', '1405/2/1', 5000, fun), // before the range: stops the walk
    ];
    final grouped = groupExpensesByHeadCategory(
      transactions,
      {'food': food, 'bread': bread, 'fun': fun},
      from: '1405/2/20',
      to: '1405/3/20',
    );
    expect(grouped.sorted.map((g) => g.category['id']), ['food', 'fun']);
    expect(grouped.sorted.map((g) => g.expense), [350, 300]);
    expect(grouped.map['food']!.transactions.map((t) => t['id']), ['1', '3']);
    expect(grouped.sorted.first.currency, 'تومان');
  });

  test('quick access: the picked tiles, else the defaults, at most four', () {
    expect(quickAccessItems(null).map((t) => t['key']), ['loan', 'budget', 'assets', 'categories']);
    expect(quickAccessItems(['goals', 'nope', 'loan']).map((t) => t['key']), ['goals', 'loan']);
  });

  testWidgets('dashboard: total, carousel, default widgets, pending ones, and removing a widget', (tester) async {
    final container = await _mount(tester, const DashboardView());
    // 5000 toman + 2 dollars in toman
    expect(find.byKey(const ValueKey('dashboard-total')), findsOneWidget);
    expect(find.byKey(const ValueKey('dashboard-breakdown')), findsOneWidget);
    expect(find.text('wa'), findsOneWidget);
    expect(find.text('کیف پول جدید'), findsOneWidget);

    // default widgets: quick access with the default tiles, latest
    // transactions (empty), and ones whose phase hasn't come yet
    expect(find.text('دسترسی سریع'), findsOneWidget);
    expect(find.text('اقساط'), findsOneWidget);
    expect(find.text('آخرین تراکنش‌ها'), findsOneWidget);
    expect(find.text('هیچ تراکنشی ندارید!'), findsOneWidget);
    expect(find.text('به زودی اضافه میشه! 😉'), findsWidgets);

    await tester.ensureVisible(find.byKey(const ValueKey('widget-options-latest-transactions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('widget-options-latest-transactions')));
    await tester.pumpAndSettle();
    expect(find.text('ویرایش ویجت'), findsOneWidget);
    await tester.tap(find.text('حذف ویجت'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    final keys = [for (final w in container.read(userProvider).data['widgets'] as List) (w as Map)['key']];
    expect(keys, isNot(contains('latest-transactions')));
    expect(find.text('آخرین تراکنش‌ها'), findsNothing);
  });

  testWidgets('dashboard: latest transactions and most spent follow the store', (tester) async {
    await _mount(
      tester,
      const DashboardView(),
      setup: (container) async {
        container.read(userProvider.notifier).patch({
          'widgets': [
            {'key': 'latest-transactions', 'name': 'آخرین تراکنش‌ها', 'index': 0},
            {'key': 'most-spent-categories', 'name': 'پر هزینه‌ترین‌ها', 'index': 1},
          ],
        });
        final store = container.read(transactionProvider.notifier);
        final categories = container.read(categoryProvider).categoryMap;
        await store.addTransaction({
          'type': 'expense',
          'amount': '1200',
          'resource': {'id': 'a'},
          'category': categories['bread'],
          'date': getCurrentJalaaliDateTime(),
          'description': 'صبحانه',
        });
      },
    );
    expect(find.textContaining('نان'), findsOneWidget);
    expect(find.text('صبحانه'), findsOneWidget);
    // most spent: the sub category counts for its head category
    expect(find.byKey(const ValueKey('most-spent-food')), findsOneWidget);
    expect(find.text('1,200 تومان'), findsOneWidget);
  });

  testWidgets('dashboard settings: remove a widget, add it back at the end', (tester) async {
    final container = await _mount(tester, const DashboardSettingsView());
    expect(find.text('ویجت‌های فعال'), findsOneWidget);
    expect(find.text('سایر ویجت‌ها'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('widget-remove-quick-access')));
    await tester.pumpAndSettle();
    List<Object?> keys() => [for (final w in container.read(userProvider).data['widgets'] as List) (w as Map)['key']];
    expect(keys(), isNot(contains('quick-access')));
    expect(find.byKey(const ValueKey('library-quick-access')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('widget-add-quick-access')));
    await tester.tap(find.byKey(const ValueKey('widget-add-quick-access')));
    await tester.pumpAndSettle();
    expect(keys().last, 'quick-access');
  });

  testWidgets('quick access settings: toggling saves; a fifth pick is refused', (tester) async {
    final container = await _mount(tester, QuickAccessSettings(onClose: () {}));
    expect(find.text('تنظیمات دسترسی سریع'), findsOneWidget);
    List<Object?> tools() => container.read(userProvider).data['quickAccessTools'] as List;

    // starts from the defaults (4 picked)
    expect(find.text('4 از 4'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('quick-access-setting-loan')));
    await tester.pumpAndSettle();
    expect(tools(), isNot(contains('loan')));
    expect(find.text('3 از 4'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('quick-access-setting-goals')));
    await tester.tap(find.byKey(const ValueKey('quick-access-setting-goals')));
    await tester.pumpAndSettle();
    expect(tools(), contains('goals'));

    await tester.ensureVisible(find.byKey(const ValueKey('quick-access-setting-notes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick-access-setting-notes')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // the toast has an overlay of its own, which the finder takes as offstage
    expect(find.text('حداکثر ۴ میانبر می‌توانید انتخاب کنید.', skipOffstage: false), findsOneWidget);
    expect(tools(), isNot(contains('notes')));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}

