// The page frame of client 2.1: the floating footer, content behind the
// header, and the category page.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/components/shared/titled_transaction_list.dart';
import 'package:poolato/components/single_instance/floating_footer.dart';
import 'package:poolato/stores/budgets/budget_notifier.dart';
import 'package:poolato/views/budget/budget_detail.dart';

import '../support/app_harness.dart';

void main() {
  String path(WidgetTester tester) => routerOf(tester).routerDelegate.currentConfiguration.last.matchedLocation;

  testWidgets('the footer: a tap and a drag open pages, and only the main ones have it', (tester) async {
    final container = await bootApp(tester, usualPhone);
    await tester.tapAt(tester.getCenter(byKey('footer-due')));
    await tester.pumpAndSettle();
    expect(path(tester), '/due');

    // dragged from there and released over the tools
    final gesture = await tester.startGesture(tester.getCenter(byKey('footer-due')));
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveTo(tester.getCenter(byKey('footer-tools')) + const Offset(6, 0));
    await tester.pump(const Duration(milliseconds: 50));
    expect(path(tester), '/due');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(path(tester), '/tools');

    await tapOn(tester, byKey('tools-header-settings'));
    expect(find.byType(FloatingFooter), findsNothing);
    await tapOn(tester, byKey('return-header-back'));
    expect(path(tester), '/tools');
    expect(find.byType(FloatingFooter), findsOneWidget);
    await endApp(tester, container);
  });

  testWidgets('the page starts under its header and scrolls behind it', (tester) async {
    final container = await bootApp(tester, smallPhone);
    routerOf(tester).go('/tools/settings');
    await tester.pumpAndSettle();
    final header = tester.getRect(byKey('return-header-back'));
    final list = find.byType(ListView).first;
    expect(tester.getTopLeft(list).dy, lessThan(header.top));
    final row = byKey('settings-sms');
    final first = row.evaluate().isEmpty ? null : tester.getTopLeft(row).dy;
    if (first != null) expect(first, greaterThan(header.bottom));
    await endApp(tester, container);
  });

  testWidgets('a short page starts right under its header', (tester) async {
    final container = await bootApp(tester, usualPhone);
    routerOf(tester).go('/tools/loan');
    await tester.pumpAndSettle();
    final header = tester.getBottomLeft(byKey('page-header')).dy;
    expect(tester.getTopLeft(byKey('installments-month-next')).dy, closeTo(header + 16, 2));
    await endApp(tester, container);
  });

  testWidgets('a category opens on its own page and leaves the statistics as they were', (tester) async {
    final container = await bootApp(tester, usualPhone);
    // the dashboard's: the last 30 days, whatever the filter is
    final spent = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('most-spent-'));
    await tapOn(tester, spent.first);
    expect(path(tester), startsWith('/transactions/category/'));
    expect(find.text('کل هزینه: 46,200 تومان'), findsOneWidget);
    expect(find.byType(TitledTransactionList), findsOneWidget);
    await tapOn(tester, byKey('return-header-back'));
    expect(path(tester), '/');

    final budgetId = container.read(budgetProvider).budgets.single['id'];
    await tapOn(tester, find.descendant(of: byKey('my-budget-$budgetId'), matching: find.byType(GestureDetector)).first);
    expect(find.byType(BudgetDetailView), findsOneWidget);
    await tapOn(tester, byKey('return-header-back'));

    routerOf(tester).go('/transactions/category/nope?type=expense');
    await tester.pumpAndSettle();
    expect(find.text('این دسته‌بندی پیدا نشد.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await endApp(tester, container);
  });
}
