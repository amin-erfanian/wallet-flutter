// The real app (router, layout, stores) with data in every feature of phases
// 6–10: each page and sheet opens without a layout or lifecycle error, on a
// usual and on a small phone, and the main loan / contact / debt flows work.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/stores/budgets/budget_notifier.dart';
import 'package:poolato/stores/contacts/contacts_notifier.dart';
import 'package:poolato/stores/debt/debt_notifier.dart';
import 'package:poolato/stores/loan/loan_notifier.dart';
import 'package:poolato/stores/reminder/reminder_notifier.dart';
import 'package:poolato/stores/transaction/transaction_notifier.dart';

import '../support/app_harness.dart';

void main() {
  for (final (name, size) in [('usual', usualPhone), ('small', smallPhone)]) {
    testWidgets('every page of phases 6–10 opens and scrolls ($name phone)', (tester) async {
      final container = await bootApp(tester, size);
      expect(tester.takeException(), isNull);
      await scrollThrough(tester);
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
        '/tools/reminders',
      ]) {
        routerOf(tester).go(path);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: path);
        // a header that takes the whole page pushes its content out of sight
        for (final header in tester.widgetList(byKey('page-header'))) {
          expect(tester.getSize(find.byWidget(header)).height, lessThan(320), reason: '$path header');
        }
        await scrollThrough(tester);
        expect(tester.takeException(), isNull, reason: '$path scrolled');
      }
      await endApp(tester, container);
    });

    testWidgets('the loan, debt, contact and budget sheets open ($name phone)', (tester) async {
      final container = await bootApp(tester, size);
      final contact = container.read(contactsProvider).contacts.first;

      Future<void> sheet(String path, String opener, String shows) async {
        routerOf(tester).go(path);
        await tester.pumpAndSettle();
        // by its start: the middle of a due date's row is its delete button on
        // a small phone
        // to the middle: the top of the page is behind its header
        await Scrollable.ensureVisible(tester.element(byKey(opener)), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tapAt(tester.getCenter(byKey(opener)) + Offset(tester.getSize(byKey(opener)).width / 2 - 12, 0));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$path $opener');
        expect(byKey(shows), findsWidgets, reason: '$path $opener');
        final navigator = Navigator.of(tester.element(byKey(shows).first));
        await scrollThrough(tester, sheet: true);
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

      routerOf(tester).go('/tools/debt');
      await tester.pumpAndSettle();
      await tapOn(tester, byKey('options-trigger'));
      await tapOn(tester, byKey('option-export'));
      expect(tester.takeException(), isNull);
      expect(byKey('debt-export-submit'), findsOneWidget);
      Navigator.of(tester.element(byKey('debt-export-submit'))).pop();
      await tester.pumpAndSettle();
      await endApp(tester, container);
    });
  }

  testWidgets('loan: an installment is marked paid, then unpaid', (tester) async {
    final container = await bootApp(tester, usualPhone);
    final loanId = container.read(loanProvider).loans.single['id'];
    List<Object?> paid() => container.read(loanProvider).loans.single['paidPayments'] as List;
    routerOf(tester).go('/tools/loan/$loanId');
    await tester.pumpAndSettle();

    await tapOn(tester, byKey('loan-installment-2'));
    expect(byKey('installment-title'), findsOneWidget);
    await saveWith(tester, byKey('installment-mark-paid'));
    expect(tester.takeException(), isNull);
    expect(paid(), containsAll([1, 2]));

    await tester.runAsync(() => container.read(loanProvider.notifier).markInstallmentUnpaid(loanId, 2));
    await tester.pumpAndSettle();
    expect(paid(), [1]);
    expect(container.read(reminderProvider).remindersOf('loan', loanId), hasLength(1));
    await endApp(tester, container);
  });

  testWidgets('contacts: one is added through the form', (tester) async {
    final container = await bootApp(tester, usualPhone);
    routerOf(tester).go('/tools/contacts');
    await tester.pumpAndSettle();
    await tapOn(tester, byKey('contacts-header-add'));
    // nothing to save without a name
    await tapOn(tester, byKey('contact-submit'));
    expect(byKey('contact-submit'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).first, 'رضا');
    await tester.pumpAndSettle();
    await saveWith(tester, byKey('contact-submit'));
    expect(tester.takeException(), isNull);
    expect(container.read(contactsProvider).contacts.map((c) => c['name']), contains('رضا'));
    await endApp(tester, container);
  });

  testWidgets('debts: a due date is added, a debt is settled without money', (tester) async {
    final container = await bootApp(tester, usualPhone);
    final id = container.read(contactsProvider).contacts.first['id'];
    routerOf(tester).go('/tools/debt/$id');
    await tester.pumpAndSettle();

    await tapOn(tester, byKey('single-debt-add-due'));
    await tester.enterText(find.descendant(of: byKey('due-amount'), matching: find.byType(EditableText)), '2500');
    await tester.pumpAndSettle();
    await saveWith(tester, byKey('due-submit'));
    expect(tester.takeException(), isNull);
    final dues = container.read(contactsProvider).contactById(id)!['dues'] as List;
    expect(dues, hasLength(3));
    expect((dues.last as Map)['amount'], '2500');

    final before = container.read(debtProvider).debts.length;
    await tapOn(tester, byKey('single-debt-settle-تومان'));
    await tapOn(tester, byKey('settle-option-without-money'));
    await saveWith(tester, byKey('settle-submit'));
    expect(tester.takeException(), isNull);
    final debts = container.read(debtProvider).debts;
    expect(debts, hasLength(before + 1));
    expect(debts.last['type'], 'claim');
    expect(debts.last['amount'], 20000);
    expect(byKey('single-debt-settle-تومان'), findsNothing);
    await endApp(tester, container);
  });

  testWidgets('the check form picks contacts, also one added from the picker', (tester) async {
    final container = await bootApp(tester, usualPhone);
    routerOf(tester).go('/tools/check');
    await tester.pumpAndSettle();
    await tapOn(tester, byKey('checks-header-add'));
    await tapOn(tester, byKey('check-contacts'));
    expect(find.text('انتخاب مخاطب'), findsWidgets);

    // Persian digits find a phone too
    await tester.enterText(byKey('input-contact-search'), '۰۹۱۲۱۱');
    await tester.pumpAndSettle();
    final ali = container.read(contactsProvider).contacts.firstWhere((c) => c['name'] == 'علی');
    await tester.tap(byKey('contact-selection-${ali['id']}'));
    await tester.pumpAndSettle();
    expect(find.text('تایید (1)'), findsOneWidget);
    await tester.enterText(byKey('input-contact-search'), 'هیچ‌کس');
    await tester.pumpAndSettle();
    expect(find.text('مخاطبی پیدا نشد'), findsOneWidget);

    await tapOn(tester, byKey('contact-selection-add'));
    await tester.enterText(byKey('input-contactName'), 'رضا');
    await tester.pumpAndSettle();
    await saveWith(tester, byKey('contact-submit'));
    // the new one is picked and the search is over
    expect(find.text('تایید (2)'), findsOneWidget);
    await tester.tap(byKey('contact-selection-confirm'));
    await tester.pumpAndSettle();
    expect(find.text('علی، رضا'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await endApp(tester, container);
  });

  testWidgets('statistics: money given to a contact is an expense of its own, by contact', (tester) async {
    final container = await bootApp(tester, usualPhone);
    final contact = container.read(contactsProvider).contacts.firstWhere((c) => c['name'] == 'علی');
    await tester.runAsync(() => container.read(transactionProvider.notifier).addTransaction({
          'type': 'transfer',
          'amount': '7000',
          'resource': {'id': 'a'},
          'resourceType': 'wallet',
          'destination': {'id': contact['id']},
          'destinationType': 'contact',
          'category': {'id': 'transfer', 'name': 'انتقال', 'icon': 'transfer', 'color': 'basil', 'type': 'transfer'},
          'date': daysFromNow(0),
          'description': '',
        }));
    routerOf(tester).go('/transactions?displayType=statistics');
    await tester.pumpAndSettle();

    final row = byKey('stat-category-transfer-to-contact');
    expect(row, findsOneWidget);
    await tapOn(tester, row);
    expect(find.text('مجموع: 7,000 تومان'), findsOneWidget);
    await tapOn(tester, byKey('category-picker'));
    // the button and the sheet's title
    expect(find.text('انتخاب مخاطب'), findsNWidgets(2));
    await tapOn(tester, byKey('subcategory-${contact['id']}'));
    expect(find.text('مجموع: 7,000 تومان'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await endApp(tester, container);
  });
}
