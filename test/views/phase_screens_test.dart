// The real app (router, layout, stores) with data in every feature of phases
// 6–10: each page and sheet opens without a layout or lifecycle error, on a
// usual and on a small phone, and the main loan / contact / debt flows work.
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

const _usual = Size(1080, 2400); // 392 x 872
const _small = Size(990, 1760); // 360 x 640

Finder _key(String key) => find.byKey(ValueKey(key));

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

String _daysFromNow(int days) {
  final p = getCurrentJalaaliDateTime().split('/').map(int.parse).toList();
  final d = addDaysToJalaali((jy: p[0], jm: p[1], jd: p[2]), days);
  return '${d.jy}/${d.jm}/${d.jd}';
}

Future<ProviderContainer> _boot(WidgetTester tester, Size size) async {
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
        'date': _daysFromNow(days),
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
      'firstPayDate': _daysFromNow(-70),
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
        {'id': 'due1', 'date': _daysFromNow(5), 'amount': '1,000', 'currency': 'تومان', 'description': 'قسط'},
        {'id': 'due2', 'date': _daysFromNow(-5), 'amount': '', 'currency': '', 'description': ''},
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
        'due': _daysFromNow(-3),
        'description': 'ناهار',
        'contact': list[contact]['id'],
        'currency': currency,
      });
    }
  });
  await tester.pumpAndSettle();
  return container;
}

Future<void> _end(WidgetTester tester, ProviderContainer container) async {
  await tester.pump(const Duration(seconds: 3)); // toasts
  await tester.pumpAndSettle();
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
  container.dispose();
}

GoRouter _router(WidgetTester tester) => GoRouter.of(tester.element(find.text('ابزار').last));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// A save on the real clock (IndexedDB, then the 800ms tick before closing).
Future<void> _save(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    await tester.tap(finder);
    await Future<void>.delayed(const Duration(milliseconds: 1300));
  });
  await tester.pumpAndSettle();
}

Future<void> _scrollThrough(WidgetTester tester, {bool sheet = false}) async {
  final scrollables = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
  if (scrollables.evaluate().isEmpty) return;
  for (var i = 0; i < 6; i++) {
    await tester.drag(sheet ? scrollables.last : scrollables.first, const Offset(0, -350), warnIfMissed: false);
    await tester.pumpAndSettle();
  }
}

void main() {
  for (final (name, size) in [('usual', _usual), ('small', _small)]) {
    testWidgets('every page of phases 6–10 opens and scrolls ($name phone)', (tester) async {
      final container = await _boot(tester, size);
      expect(tester.takeException(), isNull);
      await _scrollThrough(tester);
      expect(tester.takeException(), isNull, reason: 'dashboard');

      final loanId = container.read(loanProvider).loans.single['id'];
      final contacts = container.read(contactsProvider).contacts;
      final budgetId = container.read(budgetProvider).budgets.single['id'];
      for (final path in [
        '/dashboard-settings',
        '/widget-settings/quick-access',
        '/transactions?displayType=list',
        '/transactions?displayType=statistics',
        '/budget',
        '/budget/$budgetId',
        '/tools',
        '/tools/resources',
        '/tools/resources/a',
        '/tools/resources/b',
        '/tools/goals',
        '/tools/loan',
        '/tools/loan?displayType=loans',
        '/tools/loan/$loanId',
        '/tools/contacts',
        '/tools/debt',
        '/tools/debt/${contacts[0]['id']}',
        '/tools/debt/${contacts[1]['id']}',
        '/tools/account',
        '/tools/settings',
        '/tools/import-tx',
      ]) {
        _router(tester).go(path);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: path);
        await _scrollThrough(tester);
        expect(tester.takeException(), isNull, reason: '$path scrolled');
      }
      await _end(tester, container);
    });

    testWidgets('the loan, debt, contact and budget sheets open ($name phone)', (tester) async {
      final container = await _boot(tester, size);
      final contact = container.read(contactsProvider).contacts.first;

      Future<void> sheet(String path, String opener, String shows) async {
        _router(tester).go(path);
        await tester.pumpAndSettle();
        // by its start: the middle of a due date's row is its delete button on
        // a small phone
        await tester.ensureVisible(_key(opener));
        await tester.pumpAndSettle();
        await tester.tapAt(tester.getCenter(_key(opener)) + Offset(tester.getSize(_key(opener)).width / 2 - 12, 0));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$path $opener');
        expect(_key(shows), findsWidgets, reason: '$path $opener');
        final navigator = Navigator.of(tester.element(_key(shows).first));
        await _scrollThrough(tester, sheet: true);
        expect(tester.takeException(), isNull, reason: '$path $opener scrolled');
        navigator.pop();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$path $opener closed');
      }

      await sheet('/tools/loan', 'loan-header-add', 'loan-appearance');
      await sheet('/tools/debt', 'debt-header-add', 'debt-submit');
      await sheet('/tools/contacts', 'contacts-header-add', 'contact-submit');
      await sheet('/budget', 'budget-header-add', 'budget-submit');
      final page = '/tools/debt/${contact['id']}';
      await sheet(page, 'single-debt-record', 'debt-submit');
      await sheet(page, 'single-debt-add-due', 'due-submit');
      await sheet(page, 'single-debt-due-due1', 'due-date');
      await sheet(page, 'single-debt-settle-تومان', 'settle-submit');

      _router(tester).go('/tools/debt');
      await tester.pumpAndSettle();
      await _tap(tester, _key('options-trigger'));
      await _tap(tester, _key('option-export'));
      expect(tester.takeException(), isNull);
      expect(_key('debt-export-submit'), findsOneWidget);
      Navigator.of(tester.element(_key('debt-export-submit'))).pop();
      await tester.pumpAndSettle();
      await _end(tester, container);
    });
  }

  testWidgets('loan: an installment is marked paid, then unpaid', (tester) async {
    final container = await _boot(tester, _usual);
    final loanId = container.read(loanProvider).loans.single['id'];
    List<Object?> paid() => container.read(loanProvider).loans.single['paidPayments'] as List;
    _router(tester).go('/tools/loan/$loanId');
    await tester.pumpAndSettle();

    await _tap(tester, _key('loan-installment-2'));
    expect(_key('installment-title'), findsOneWidget);
    await _save(tester, _key('installment-mark-paid'));
    expect(tester.takeException(), isNull);
    expect(paid(), containsAll([1, 2]));

    await tester.runAsync(() => container.read(loanProvider.notifier).markInstallmentUnpaid(loanId, 2));
    await tester.pumpAndSettle();
    expect(paid(), [1]);
    expect(container.read(reminderProvider).remindersOf('loan', loanId), hasLength(1));
    await _end(tester, container);
  });

  testWidgets('contacts: one is added through the form', (tester) async {
    final container = await _boot(tester, _usual);
    _router(tester).go('/tools/contacts');
    await tester.pumpAndSettle();
    await _tap(tester, _key('contacts-header-add'));
    await tester.enterText(find.byType(EditableText).first, 'رضا');
    await tester.pumpAndSettle();
    await _save(tester, _key('contact-submit'));
    expect(tester.takeException(), isNull);
    expect(container.read(contactsProvider).contacts.map((c) => c['name']), contains('رضا'));
    await _end(tester, container);
  });

  testWidgets('debts: a due date is added, a debt is settled without money', (tester) async {
    final container = await _boot(tester, _usual);
    final id = container.read(contactsProvider).contacts.first['id'];
    _router(tester).go('/tools/debt/$id');
    await tester.pumpAndSettle();

    await _tap(tester, _key('single-debt-add-due'));
    await tester.enterText(find.descendant(of: _key('due-amount'), matching: find.byType(EditableText)), '2500');
    await tester.pumpAndSettle();
    await _save(tester, _key('due-submit'));
    expect(tester.takeException(), isNull);
    final dues = container.read(contactsProvider).contactById(id)!['dues'] as List;
    expect(dues, hasLength(3));
    expect((dues.last as Map)['amount'], '2500');

    final before = container.read(debtProvider).debts.length;
    await _tap(tester, _key('single-debt-settle-تومان'));
    await _tap(tester, _key('settle-option-without-money'));
    await _save(tester, _key('settle-submit'));
    expect(tester.takeException(), isNull);
    final debts = container.read(debtProvider).debts;
    expect(debts, hasLength(before + 1));
    expect(debts.last['type'], 'claim');
    expect(debts.last['amount'], 20000);
    expect(_key('single-debt-settle-تومان'), findsNothing);
    await _end(tester, container);
  });
}
