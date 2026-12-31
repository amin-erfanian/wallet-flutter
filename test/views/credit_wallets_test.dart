// Credit wallets in the real app: the form, the list and its filters, a
// purchase in installments with its down payment, the wallet's page, paying
// the bill, editing and deleting, on a usual and on a small phone.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/components/view_component/transactions/edit_transaction/edit_transaction.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/layout/main_layout.dart';
import 'package:poolato/stores/category/category_notifier.dart';
import 'package:poolato/stores/resource/resource_notifier.dart';
import 'package:poolato/stores/transaction/transaction_notifier.dart';
import 'package:poolato/utilities/credit_bill_utilities.dart';
import 'package:poolato/views/add_transaction/add_transaction_view.dart';

import '../support/app_harness.dart' hide byKey, saveWith, tapOn;

const int m = 1000000;

typedef _Rec = Map<String, dynamic>;

final _wallet = <String, dynamic>{
  'id': 'snapp',
  'name': 'اسنپ‌پی',
  'type': 'credit',
  'currency': 'تومان',
  'currentBalance': 0,
  'openingBalance': 0,
  'icon': 'credit-card',
  'color': 'powder-blue',
  'index': 3,
  'lastModified': 1,
  'credit': {
    'providerKey': 'snapppay',
    'monthly': {'limit': 10 * m},
    'installment': {
      'limit': 20 * m,
      'counts': [3, 4],
    },
    'opening': {'date': daysFromNow(0), 'monthly': 0, 'installment': 0, 'installmentsCount': 0},
  },
};

// also what's scrolled away
Finder byKey(String key) => find.byKey(ValueKey(key), skipOffstage: false);

// to the middle, so no header covers it
Future<void> _show(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
}

Future<void> tapOn(WidgetTester tester, Finder finder) async {
  await _show(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// A save on the real clock (the database, then the 800ms tick).
Future<void> saveWith(WidgetTester tester, Finder finder) async {
  await _show(tester, finder);
  await tester.runAsync(() async {
    await tester.tap(finder);
    await Future<void>.delayed(const Duration(milliseconds: 2000));
  });
  await tester.pumpAndSettle();
}

BuildContext _context(WidgetTester tester) => tester.element(find.byType(MainLayout));

num _balance(ProviderContainer c, String id) =>
    c.read(resourceProvider).resourceList.firstWhere((r) => r['id'] == id)['currentBalance'] as num;

CreditStatement _statement(ProviderContainer c) => c.read(creditStatementsProvider)['snapp']!;

Future<void> _addWallet(WidgetTester tester, ProviderContainer container) async {
  await tester.runAsync(() async {
    await dbPromise.putRecords('resources', [_wallet]);
    await container.read(resourceProvider.notifier).getResourceList();
  });
  await tester.pumpAndSettle();
}

/// 8M in 4 installments, the first one (2M) paid now from wallet a.
Future<_Rec> _addPurchase(WidgetTester tester, ProviderContainer container) async {
  final date = daysFromNow(0);
  final plan =
      buildPurchasePlan(kind: 'installment', count: 4, downPayment: 2 * m, installmentAmount: 2 * m, amount: 8 * m, date: date);
  late _Rec saved;
  await tester.runAsync(() async {
    final category = container.read(categoryProvider).categories.firstWhere((c) => c['type'] == 'expense');
    final source = container.read(sortedResourcesProvider).firstWhere((r) => r['id'] == 'a');
    saved = (await container.read(transactionProvider.notifier).addCreditPurchase({
      'type': 'expense',
      'amount': '8,000,000',
      'resource': {..._wallet},
      'currency': 'تومان',
      'category': category,
      'date': date,
      'description': 'گوشی',
      'credit': plan.credit,
      'hasCommission': false,
      'commissionAmount': '',
    }, source))!;
  });
  await tester.pumpAndSettle();
  return saved;
}

void main() {
  for (final (name, size) in [('usual', usualPhone), ('small', smallPhone)]) {
    testWidgets('a credit wallet is added, listed and filtered ($name phone)', (tester) async {
      final container = await bootApp(tester, size);
      // the free plan has room for two wallets
      await tester.runAsync(() async {
        for (final id in ['b', 'c']) {
          final wallet = container.read(resourceProvider).resourceList.firstWhere((r) => r['id'] == id);
          await container.read(resourceProvider.notifier).deleteResource(wallet);
        }
      });
      final total = container.read(resourceProvider).resourceList.length;
      routerOf(tester).go('/tools/resources');
      await tester.pumpAndSettle();
      final balanceBefore = tester.widget<Text>(byKey('resources-total')).data;

      await tapOn(tester, byKey('resources-filter-credit'));
      expect(find.text('هنوز کیف اعتباری نداری'), findsOneWidget);
      await tapOn(tester, byKey('credit-wallets-add'));

      // a service of the user's own needs a name and a limit
      await tapOn(tester, byKey('credit-provider-custom'));
      await tapOn(tester, byKey('credit-submit'));
      expect(find.text('نام سرویس الزامی است.'), findsOneWidget);

      await tapOn(tester, byKey('credit-provider-snapppay'));
      await tester.enterText(byKey('input-credit-monthly-limit'), '10000000');
      await tester.enterText(byKey('input-credit-monthly-used'), '20000000');
      await tester.pumpAndSettle();
      await tapOn(tester, byKey('credit-submit'));
      expect(find.text('بیشتر از سقف اعتبار است.'), findsOneWidget);
      await tester.enterText(byKey('input-credit-monthly-used'), '1000000');
      await tester.pumpAndSettle();

      // due by its purchase date, which must be picked
      expect(byKey('credit-monthly-due'), findsOneWidget);
      expect(byKey('field-creditMonthlyPurchaseDate'), findsNothing);
      await tapOn(tester, find.text('تاریخ خرید'));
      expect(byKey('field-creditMonthlyPurchaseDate'), findsOneWidget);
      await tapOn(tester, byKey('credit-submit'));
      expect(find.text('تاریخ خرید را انتخاب کنید.'), findsOneWidget);
      await tapOn(tester, find.text('اول ماه'));
      expect(byKey('field-creditMonthlyPurchaseDate'), findsNothing);
      await saveWith(tester, byKey('credit-submit'));

      expect(container.read(resourceProvider).resourceList, hasLength(total + 1));
      final wallet = container.read(creditWalletsProvider).single;
      expect(wallet['currentBalance'], -m);
      expect((wallet['credit'] as Map).containsKey('settlement'), isFalse);
      expect(wallet['credit']['opening']['monthlyDate'], isNull);
      expect(container.read(creditStatementsProvider)[wallet['id']]!.owed, m);
      expect(byKey('credit-wallet-${wallet['id']}'), findsOneWidget);

      // it isn't money the user has
      expect(container.read(sortedResourcesProvider).any((r) => r['id'] == wallet['id']), isFalse);
      await tapOn(tester, byKey('resources-filter-all'));
      expect(tester.widget<Text>(byKey('resources-total')).data, balanceBefore);
      await tapOn(tester, byKey('resources-filter-bank'));
      expect(find.text('کیف پولی از این نوع نداری'), findsOneWidget);
      await endApp(tester, container);
    });

    testWidgets('a purchase in installments with a down payment ($name phone)', (tester) async {
      final container = await bootApp(tester, size);
      await _addWallet(tester, container);
      final before = _balance(container, 'a');

      showAddTransaction(_context(tester), prefill: {'type': 'expense'});
      await tester.pumpAndSettle();
      await tester.enterText(byKey('input-amount'), '8000000');
      await tester.pumpAndSettle();
      await tapOn(tester, byKey('field-resource'));
      await tapOn(tester, byKey('resource-item-snapp'));
      expect(byKey('credit-repayment'), findsOneWidget);
      expect(find.text('مبلغ خرید'), findsOneWidget);
      expect(byKey('has-commission'), findsNothing);

      await tapOn(tester, find.descendant(of: byKey('credit-repayment'), matching: find.text('اقساطی')));
      await tapOn(tester, byKey('repayment-count-4'));
      await tapOn(tester, find.descendant(of: byKey('credit-repayment'), matching: find.text('تاریخ خرید')));
      TextField input(String field) => tester.widget<TextField>(byKey('input-$field'));
      expect(input('creditDownPayment').controller!.text, '2,000,000');
      expect(input('creditInstallmentAmount').controller!.text, '2,000,000');
      // the service charges 250,000 on each
      await tester.enterText(byKey('input-creditInstallmentAmount'), '2250000');
      await tester.pumpAndSettle();
      expect(find.textContaining('قسط 3 از 3', findRichText: true, skipOffstage: false), findsOneWidget);

      await tapOn(tester, byKey('field-category'));
      final category = container.read(categoryProvider).categories.firstWhere((c) => c['type'] == 'expense');
      await tapOn(tester, find.text('${category['name']}').last);
      await saveWith(tester, byKey('add-transaction-submit'));

      final purchase = container
          .read(transactionProvider)
          .transactionList
          .firstWhere((t) => t['credit'] is Map && t['credit']['kind'] == 'installment');
      expect(purchase['commissionAmount'], anyOf('750,000', 750000));
      expect(purchase['credit']['dueOn'], 'purchase-day');
      expect(container.read(transactionProvider.notifier).getDownPayments(purchase['id']), hasLength(1));
      expect(_balance(container, 'a'), before - 2 * m);
      expect(_balance(container, 'snapp'), -6.75 * m);
      expect(_statement(container).owed, 6.75 * m);
      await endApp(tester, container);
    });

    testWidgets('its page: the bill is paid, then the wallet is deleted ($name phone)', (tester) async {
      final container = await bootApp(tester, size);
      await _addWallet(tester, container);
      final purchase = await _addPurchase(tester, container);
      routerOf(tester).go('/tools/resources/credit/snapp');
      await tester.pumpAndSettle();
      expect(byKey('credit-wallet-detail-snapp'), findsOneWidget);
      expect(tester.widget<Text>(byKey('credit-bill-remaining')).data, '2,000,000');
      expect(byKey('credit-purchase-${purchase['id']}'), findsOneWidget);
      await scrollThrough(tester);

      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000), warnIfMissed: false);
      routerOf(tester).go('/tools/resources');
      await tester.pumpAndSettle();
      await tapOn(tester, byKey('credit-wallet-snapp'));
      await tapOn(tester, byKey('credit-bill-pay'));
      await saveWith(tester, byKey('add-transaction-submit'));
      expect(_statement(container).owed, 4 * m);
      expect(_statement(container).purchases.single.paidCount, 1);
      expect(_balance(container, 'snapp'), -4 * m);

      await tapOn(tester, byKey('options-trigger').last);
      await tapOn(tester, byKey('option-delete'));
      await saveWith(tester, find.text('حذف کن!'));
      expect(container.read(creditWalletsProvider), isEmpty);
      expect(byKey('credit-wallet-detail-snapp'), findsNothing);
      await endApp(tester, container);
    });

    testWidgets('its card on the dashboard shows what is left of each credit ($name phone)', (tester) async {
      final container = await bootApp(tester, size);
      await _addWallet(tester, container);
      await _addPurchase(tester, container);
      routerOf(tester).go('/');
      await tester.pumpAndSettle();
      final card = byKey('carousel-resource-snapp');
      expect(card, findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('ماهانه (تومان)'), skipOffstage: false), findsOneWidget);
      expect(tester.widget<Text>(byKey('credit-left-monthly')).data, '10,000,000');
      expect(tester.widget<Text>(byKey('credit-left-installment')).data, '14,000,000');
      expect(tester.getSize(card).height, tester.getSize(byKey('carousel-resource-a')).height);
      await tapOn(tester, card);
      expect(byKey('credit-wallet-detail-snapp'), findsOneWidget);
      await endApp(tester, container);
    });

    testWidgets('its bills are among the installments ($name phone)', (tester) async {
      final container = await bootApp(tester, size);
      await _addWallet(tester, container);
      await _addPurchase(tester, container);
      routerOf(tester).go('/tools/loan');
      await tester.pumpAndSettle();
      await tapOn(tester, byKey('installments-month-next'));
      final row = byKey('installment-row-credit-snapp-1');
      expect(row, findsOneWidget);
      await tapOn(tester, row);
      expect(byKey('credit-wallet-detail-snapp'), findsOneWidget);
      await endApp(tester, container);
    });
  }

  testWidgets('editing a purchase keeps, moves or drops its down payment', (tester) async {
    final container = await bootApp(tester, usualPhone);
    await _addWallet(tester, container);
    final before = _balance(container, 'a');
    final purchase = await _addPurchase(tester, container);
    final store = container.read(transactionProvider.notifier);
    _Rec stored() => container.read(transactionProvider).transactionList.firstWhere((t) => t['id'] == purchase['id']);

    // saved again unchanged
    showEditTransaction(_context(tester), {...stored()});
    await tester.pumpAndSettle();
    expect(byKey('credit-repayment'), findsOneWidget);
    await saveWith(tester, byKey('edit-transaction-submit'));
    expect(store.getDownPayments(purchase['id']), hasLength(1));
    expect(_balance(container, 'a'), before - 2 * m);
    expect(_balance(container, 'snapp'), -6 * m);

    // paid from the bank account after all: no plan, no down payment
    showEditTransaction(_context(tester), {...stored()});
    await tester.pumpAndSettle();
    await tapOn(tester, byKey('field-resource'));
    await tapOn(tester, byKey('resource-item-a').last);
    await saveWith(tester, byKey('edit-transaction-submit'));
    expect(stored()['credit'], isNull);
    expect(store.getDownPayments(purchase['id']), isEmpty);
    expect(_balance(container, 'a'), before - 8 * m);
    expect(_balance(container, 'snapp'), 0);
    await endApp(tester, container);
  });

  testWidgets('deleting a purchase deletes its down payment', (tester) async {
    final container = await bootApp(tester, usualPhone);
    await _addWallet(tester, container);
    final before = _balance(container, 'a');
    final purchase = await _addPurchase(tester, container);
    await tester.runAsync(() => container.read(transactionProvider.notifier).deleteTransaction(purchase));
    await tester.pumpAndSettle();
    expect(_balance(container, 'a'), before);
    expect(_balance(container, 'snapp'), 0);
    expect(_statement(container).owed, 0);
    await endApp(tester, container);
  });
}
