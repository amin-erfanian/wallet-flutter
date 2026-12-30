// The real app (router, layout, stores) on an in-memory database with data in
// every feature of phases 6–10, and the steps the screen tests share.
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:poolato/app.dart';
import 'package:poolato/constants/widgets.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/layout/main_layout.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/stores/budget_filter/budget_filter_notifier.dart';
import 'package:poolato/stores/budgets/budget_notifier.dart';
import 'package:poolato/stores/category/category_notifier.dart';
import 'package:poolato/stores/contacts/contacts_notifier.dart';
import 'package:poolato/stores/debt/debt_notifier.dart';
import 'package:poolato/stores/loan/loan_notifier.dart';
import 'package:poolato/stores/reminder/reminder_notifier.dart';
import 'package:poolato/stores/transaction/transaction_notifier.dart';
import 'package:poolato/utilities/jalaali_calculations.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool _fontsLoaded = false;

const usualPhone = Size(1080, 2400); // 392 x 872
const smallPhone = Size(990, 1760); // 360 x 640

Finder byKey(String key) => find.byKey(ValueKey(key));

Map<String, dynamic> _wallet(String id, num balance, String currency, int index) => {
      'id': id,
      'name': 'w$id',
      'currentBalance': balance,
      'openingBalance': balance,
      'currency': currency,
      'type': 'cash',
      'icon': 'wallet',
      'color': 'blue',
      'index': index,
      'lastModified': 1,
    };

String daysFromNow(int days) {
  final p = getCurrentJalaaliDateTime().split('/').map(int.parse).toList();
  final d = addDaysToJalaali((jy: p[0], jm: p[1], jd: p[2]), days);
  return '${d.jy}/${d.jm}/${d.jd}';
}

Future<ProviderContainer> bootApp(WidgetTester tester, Size size) async {
  // the Plus card's star loops; reduced motion lets pumpAndSettle settle
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async => null,
  );
  // the deep-link plugin
  for (final channel in ['com.llfbandit.app_links/messages', 'com.llfbandit.app_links/events']) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(channel), (call) async => null);
  }
  if (!_fontsLoaded) {
    final loader = FontLoader('IranYekan')
      ..addFont(rootBundle.load('assets/fonts/iran-yekan-regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/iran-yekan-bold.ttf'))
      ..addFont(rootBundle.load('assets/fonts/iran-yekan-black.ttf'));
    await loader.load();
    _fontsLoaded = true;
  }
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({
    'user': jsonEncode({'hasSeenIntro': true, 'widgets': WIDGETS}),
  });
  LocalStorage.resetForTesting();
  await LocalStorage.init();
  setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()));
  final container = ProviderContainer();

  await tester.runAsync(() async {
    await dbPromise.putRecords('resources', [
      _wallet('a', 5000000, 'تومان', 0),
      _wallet('b', 700, 'دلار', 1),
      _wallet('c', 90000, 'ریال', 2),
    ]);
  });
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: PoolatoApp(container: container)));
  await tester.pumpAndSettle();

  container.read(budgetFilterProvider.notifier).initializePeriodContexts();
  final period = container.read(budgetFilterProvider).date;
  await tester.runAsync(() async {
    final categories = container.read(categoryProvider).categories;
    final expense = categories.firstWhere((c) => c['type'] == 'expense' && c['parentId'] == null);
    final transactions = container.read(transactionProvider.notifier);
    for (final (days, amount) in [(0, '1200'), (-1, '45000'), (-40, '300')]) {
      await transactions.addTransaction({
        'type': 'expense',
        'amount': amount,
        'resource': {'id': 'a'},
        'category': expense,
        'date': daysFromNow(days),
        'description': 'خرید',
      });
    }
    await container.read(budgetProvider.notifier).addBudget(
      {'category': expense, 'type': 'expense', 'amount': '50,000', 'currency': 'تومان', 'date': period},
    );
    final loan = await container.read(loanProvider.notifier).addLoan({
      'title': 'وام مسکن',
      'amount': '1000000',
      'currency': 'تومان',
      'totalPaymentsCount': 12,
      'firstPayDate': daysFromNow(-70),
      'paymentPeriod': {
        'every': 1,
        'period': {'name': 'ماه', 'value': 'month'},
      },
      'paidPayments': [1],
      'icon': 'wallet',
      'color': 'blue',
      'index': 0,
      'description': '',
    });
    await container.read(reminderProvider.notifier).setTargetReminders(
      {'type': 'loan', 'id': loan['id']},
      [
        {'offsetDays': 1, 'time': '09:00'},
      ],
    );
    final contacts = container.read(contactsProvider.notifier);
    await contacts.addContact({
      'name': 'علی',
      'phone': '09121111111',
      'note': 'دوست',
      'icon': 'user',
      'color': 'blue',
      'dues': [
        {'id': 'due1', 'date': daysFromNow(5), 'amount': '1,000', 'currency': 'تومان', 'description': 'قسط'},
        {'id': 'due2', 'date': daysFromNow(-5), 'amount': '', 'currency': '', 'description': ''},
      ],
    });
    await contacts.addContact({'name': 'سارا', 'phone': '', 'note': '', 'icon': 'user', 'color': 'red'});
    final list = container.read(contactsProvider).contacts;
    final debts = container.read(debtProvider.notifier);
    for (final (contact, type, amount, currency) in [
      (0, 'debt', '20000', 'تومان'),
      (0, 'claim', '50', 'دلار'),
      (1, 'claim', '7000', 'تومان'),
    ]) {
      await debts.addDebt({
        'type': type,
        'amount': amount,
        'due': daysFromNow(-3),
        'description': 'ناهار',
        'contact': list[contact]['id'],
        'currency': currency,
      });
    }
  });
  await tester.pumpAndSettle();
  return container;
}

Future<void> endApp(WidgetTester tester, ProviderContainer container) async {
  await tester.pump(const Duration(seconds: 3)); // toasts
  await tester.pumpAndSettle();
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
  container.dispose();
}

GoRouter routerOf(WidgetTester tester) => GoRouter.of(tester.element(find.byType(MainLayout)));

Future<void> tapOn(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// A save on the real clock (IndexedDB, then the 800ms tick before closing).
Future<void> saveWith(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    await tester.tap(finder);
    await Future<void>.delayed(const Duration(milliseconds: 1300));
  });
  await tester.pumpAndSettle();
}

Future<void> scrollThrough(WidgetTester tester, {bool sheet = false}) async {
  final scrollables = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
  if (scrollables.evaluate().isEmpty) return;
  for (var i = 0; i < 6; i++) {
    await tester.drag(sheet ? scrollables.last : scrollables.first, const Offset(0, -350), warnIfMissed: false);
    await tester.pumpAndSettle();
  }
}
