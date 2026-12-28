import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/router/config/route_names.dart';
import 'package:poolato/stores/category/category_notifier.dart';
import 'package:poolato/stores/resource/resource_notifier.dart';
import 'package:poolato/theme/app_theme.dart';
import 'package:poolato/views/tools/category/category_list.dart';
import 'package:poolato/views/tools/resources/resource_detail.dart';
import 'package:poolato/views/tools/resources/resources.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

bool _fontsLoaded = false;

// A wallet opens its own page (route resource-detail), so the wallets page
// is mounted under a router with that route.
GoRouter _resourcesRouter() => GoRouter(
      initialLocation: '/tools/resources',
      routes: [
        GoRoute(
          path: '/tools/resources',
          name: RouteNames.resources,
          builder: (_, _) => const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: ResourcesView()),
          ),
          routes: [
            GoRoute(
              path: ':id',
              name: RouteNames.resourceDetail,
              builder: (_, state) => Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(body: ResourceDetailView(resourceId: state.pathParameters['id'] ?? '')),
              ),
            ),
          ],
        ),
      ],
    );

Future<ProviderContainer> _mount(WidgetTester tester, Widget view, {GoRouter? router}) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async => null,
  );
  // real IranYekan metrics, so fixed-size boxes don't overflow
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

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: ToastificationWrapper(
      child: router != null
          ? MaterialApp.router(
              theme: buildPoolatoTheme(isDark: false, palette: 'spring'),
              routerConfig: router,
            )
          : MaterialApp(
              theme: buildPoolatoTheme(isDark: false, palette: 'spring'),
              home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: view)),
            ),
    ),
  ));
  await tester.pumpAndSettle();
  return container;
}

Future<void> _drainToasts(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

Finder _input(String name) => find.byKey(ValueKey('input-$name'));

void main() {
  testWidgets('wallets: add a non-bank wallet through the type sheet, then edit it', (tester) async {
    final container = await _mount(tester, const SizedBox(), router: _resourcesRouter());

    await tester.tap(find.byKey(const ValueKey('resources-add')));
    await tester.pumpAndSettle();
    expect(find.text('افزودن کیف پول'), findsWidgets);
    expect(find.text('ساخت کیف پول بانکی'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('resource-type-cash')));
    await tester.pumpAndSettle();
    expect(find.text('ساخت کیف پول غیربانکی'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('resource-type-submit')));
    await tester.pumpAndSettle();
    expect(find.text('افزودن کیف پول غیربانکی'), findsOneWidget);

    // the name is required
    await tester.tap(find.byKey(const ValueKey('resource-submit')));
    await tester.pumpAndSettle();
    expect(find.text('نام کیف پول الزامی است.'), findsOneWidget);

    await tester.enterText(_input('resourceName'), 'نقد');
    await tester.enterText(_input('balance'), '۱۲۰۰');
    await tester.pumpAndSettle();
    expect(find.text('1,200'), findsOneWidget);
    // a leading zero is rejected
    await tester.enterText(_input('balance'), '05');
    await tester.pumpAndSettle();
    expect(find.text('1,200'), findsOneWidget);

    // back returns to the type sheet, which kept the type and the form
    await tester.tap(find.byKey(const ValueKey('sheet-back')));
    await tester.pumpAndSettle();
    expect(find.text('افزودن کیف پول غیربانکی'), findsNothing);
    expect(find.text('ساخت کیف پول غیربانکی'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('resource-type-submit')));
    await tester.pumpAndSettle();
    expect(find.text('1,200'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('resource-submit')));
    await tester.pumpAndSettle();
    expect(find.text('افزودن کیف پول غیربانکی'), findsNothing);

    final list = container.read(resourceProvider).resourceList;
    expect(list, hasLength(1));
    expect(list.single['name'], 'نقد');
    expect(list.single['currentBalance'], 1200);
    expect(list.single['openingBalance'], 1200);
    expect(list.single['type'], 'cash');
    expect(find.text('نقد'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('resources-total'))).data, '1,200');
    // the summary's total and the wallet's row
    expect(find.text('1,200'), findsNWidgets(2));

    // a wallet opens its page (its transactions), with its edit button
    await tester.tap(find.byKey(ValueKey('resource-${list.single['id']}')));
    await tester.pumpAndSettle();
    final detail = find.byKey(ValueKey('resource-detail-${list.single['id']}'));
    expect(detail, findsOneWidget);
    expect(find.text('هیچ تراکنشی ندارید..'), findsOneWidget);
    expect(container.read(resourceProvider).selectedResourceId, list.single['id']);
    // without the transaction store's hook (set in app.dart) the balance stays read-only
    await tester.tap(find.byKey(const ValueKey('resource-page-edit')));
    await tester.pumpAndSettle();
    expect(find.text('ویرایش کیف پول غیربانکی'), findsOneWidget);
    expect(find.text('موجودی فعلی'), findsOneWidget);
    final balanceField = tester.widget<TextField>(_input('balance'));
    expect(balanceField.enabled, isFalse);

    await tester.enterText(_input('resourceName'), 'کیف');
    await tester.tap(find.byKey(const ValueKey('resource-submit')));
    await tester.pumpAndSettle();
    expect(container.read(resourceProvider).resourceList.single['name'], 'کیف');
    expect(container.read(resourceProvider).resourceList.single['currentBalance'], 1200);
    expect(find.text('کیف'), findsWidgets);

    // back returns to the wallets and clears the selection
    await tester.tap(find.byKey(const ValueKey('return-header-back')));
    await tester.pumpAndSettle();
    expect(detail, findsNothing);
    expect(find.byKey(const ValueKey('resources-header-add')), findsOneWidget);
    expect(container.read(resourceProvider).selectedResourceId, '');
    await _drainToasts(tester);
  });

  testWidgets('wallets: a bank card number picks the bank, its logo and name', (tester) async {
    final container = await _mount(tester, const ResourcesView());

    await tester.tap(find.byKey(const ValueKey('resources-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('resource-type-submit')));
    await tester.pumpAndSettle();
    expect(find.text('افزودن کیف پول بانکی'), findsOneWidget);

    // no bank: both errors
    await tester.tap(find.byKey(const ValueKey('resource-submit')));
    await tester.pumpAndSettle();
    expect(container.read(resourceProvider).resourceList, isEmpty);

    await tester.enterText(_input('cardNumber'), '۶۰۳۷۹۹۱۲۳۴');
    await tester.pumpAndSettle();
    expect(find.text('6037 9912 34'), findsOneWidget);
    expect(find.text('ملی ایران'), findsOneWidget);

    // a partial card number is a mistake
    await tester.tap(find.byKey(const ValueKey('resource-submit')));
    await tester.pumpAndSettle();
    expect(find.text('شماره کارت باید ۱۶ رقم باشد.'), findsOneWidget);

    await tester.enterText(_input('cardNumber'), '6037991234567890');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('resource-submit')));
    await tester.pumpAndSettle();

    final wallet = container.read(resourceProvider).resourceList.single;
    expect(wallet['bankKey'], 'melli');
    expect(wallet['name'], 'ملی ایران');
    expect(wallet['icon'], 'banks/melli');
    expect(wallet['color'], 'bank');
    expect(wallet['cardNumber'], '6037 9912 3456 7890');
    expect(wallet['smsReadingEnabled'], false);
    await _drainToasts(tester);
  });

  testWidgets('wallets: the sort menu switches to balance order', (tester) async {
    final container = await _mount(tester, const ResourcesView());
    await tester.runAsync(() async {
      final store = container.read(resourceProvider.notifier);
      await store.createResource({'name': 'کم', 'currentBalance': '10', 'currency': 'تومان', 'type': 'cash', 'icon': 'wallet', 'color': 'blue'});
      await store.createResource({'name': 'زیاد', 'currentBalance': '900', 'currency': 'تومان', 'type': 'cash', 'icon': 'wallet', 'color': 'blue'});
    });
    await tester.pumpAndSettle();
    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(top('کم'), lessThan(top('زیاد')));
    expect(tester.widget<Text>(find.byKey(const ValueKey('resources-total'))).data, '910');

    await tester.tap(find.byKey(const ValueKey('options-trigger')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('option-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('option-balance')));
    await tester.pumpAndSettle();

    expect(container.read(resourceProvider).sortMode, 'balance');
    expect(top('زیاد'), lessThan(top('کم')));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('categories: add, switch type, edit and delete', (tester) async {
    final container = await _mount(tester, const CategoryListView());
    await tester.runAsync(() => container.read(categoryProvider.notifier).getCategories());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('category-add')));
    await tester.pumpAndSettle();
    // the title and the button
    expect(find.text('افزودن دسته‌بندی'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('category-color-coral')));
    await tester.enterText(find.byKey(const ValueKey('input-categoryName')), 'کتاب');
    await tester.pump(); // the button is enabled now
    await tester.tap(find.byKey(const ValueKey('category-submit')));
    await tester.pumpAndSettle();
    expect(find.text('افزودن دسته‌بندی'), findsNothing);

    Map<String, dynamic>? stored() => container
        .read(categoryProvider)
        .categories
        .where((c) => c['name'] == 'کتاب' && c['isDeleted'] != true)
        .firstOrNull;
    expect(stored()?['type'], 'expense');
    expect(stored()?['color'], 'coral');
    // added at the end of the (seeded) list
    Future<void> scrollTo(Finder finder) =>
        tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
    await scrollTo(find.text('کتاب'));
    expect(find.text('کتاب'), findsOneWidget);

    // the income list doesn't have it (the switch scrolls with the list)
    await tester.scrollUntilVisible(find.byKey(const ValueKey('type-income')), -200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('type-income')));
    await tester.pumpAndSettle();
    expect(find.text('کتاب'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('type-expense')));
    await tester.pumpAndSettle();

    await scrollTo(find.byKey(ValueKey('category-${stored()!['id']}')));
    await tester.tap(find.byKey(ValueKey('category-${stored()!['id']}')));
    await tester.pumpAndSettle();
    expect(find.text('ویرایش دسته‌بندی'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('input-categoryName')), 'کتاب‌ها');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('category-submit')));
    await tester.pumpAndSettle();
    expect(find.text('کتاب‌ها'), findsOneWidget);

    final id = container.read(categoryProvider).categories.firstWhere((c) => c['name'] == 'کتاب‌ها')['id'];
    await tester.tap(find.byKey(ValueKey('category-$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف کن!'));
    await tester.pumpAndSettle();
    expect(find.text('کتاب‌ها'), findsNothing);
    expect(container.read(categoryProvider).categories.where((c) => c['id'] == id && c['isDeleted'] != true), isEmpty);
    await _drainToasts(tester);
  });

  testWidgets('wallets: the summary card and the header transfer (add transaction on its transfer tab)', (tester) async {
    final container = await _mount(tester, const ResourcesView());
    await tester.runAsync(() async {
      await dbPromise.putRecords('resources', [
        {
          'id': 'a',
          'name': 'wa',
          'currentBalance': 5000000,
          'openingBalance': 5000000,
          'currency': 'تومان',
          'type': 'cash',
          'icon': 'wallet',
          'color': 'blue',
          'index': 0,
          'lastModified': 1,
        },
      ]);
      await container.read(resourceProvider.notifier).getResourceList();
    });
    await tester.pumpAndSettle();
    expect(find.text('موجودی کل کیف پول‌ها'), findsOneWidget);
    expect(find.text('5,000,000'), findsWidgets);
    // no foreign currency: no breakdown link
    expect(find.text('(سایر ارزها)'), findsNothing);
    expect(find.bySemanticsLabel('انتقال بین حساب‌ها'), findsOneWidget); // the header button's label

    await tester.tap(find.byKey(const ValueKey('resources-header-transfer')));
    await tester.pumpAndSettle();
    expect(find.text('افزودن تراکنش'), findsWidgets);
    expect(find.text('به حساب'), findsOneWidget);
  });
}
