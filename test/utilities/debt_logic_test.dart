import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/composables/use_main_currency.dart';
import 'package:poolato/constants/jalaali_data.dart';
import 'package:poolato/modules/debt_exporter/debt_exporter.dart';
import 'package:poolato/stores/debt/debt_notifier.dart' show DebtGroup;
import 'package:poolato/utilities/contact_balances.dart';
import 'package:poolato/utilities/jalaali_calculations.dart';
import 'package:poolato/views/tools/debt/exporter.dart' show debtExportItems;

const _toman = MainCurrency(mainCurrency: {'name': 'تومان'});
const _rial = MainCurrency(mainCurrency: {'name': 'ریال'});

void main() {
  final contact = <String, dynamic>{
    'id': 'c1',
    'name': 'علی',
    'balance': {'IRR': -10000, 'USD': 2},
  };
  final Map<Object?, DebtGroup> grouped = {
    'c1': (
      debts: const <Map<String, dynamic>>[],
      balances: [(currency: 'تومان', debtCount: 1, balance: 500)],
    ),
  };

  group('contact balances', () {
    test('rial and toman join into the main currency; others stay apart', () {
      final balances = contactConsolidatedBalances(contact, grouped, _toman,
          debtWord: 'بدهکار', claimWord: 'طلبکار', useMainConversion: true);
      expect(balances, hasLength(2));
      // -10000 rial (-1000 toman) + 500 toman
      expect(balances[0].currency, 'تومان');
      expect(balances[0].amount, -500);
      expect(balances[0].amountText, '500');
      expect(balances[0].statusText, 'بدهکار');
      expect(balances[1].currency, 'USD');
      expect(balances[1].currencyName, 'دلار');
      expect(balances[1].amount, 2);
      expect(balances[1].statusText, 'طلبکار');
    });

    test('a contact without an id has no balances', () {
      expect(contactConsolidatedBalances({'name': 'x'}, grouped, _toman), isEmpty);
    });

    test('the total converts every currency to the main one', () {
      // 500 - 1000 + 2 dollars (137,700 toman)
      expect(contactTotalInMain(contact, grouped, _toman), 137200);
    });
  });

  group('next due date', () {
    final now = DateTime(2026, 12, 26);
    String shifted(int days) {
      final p = getCurrentJalaaliDateTime(now: now).split('/').map(int.parse).toList();
      final d = addDaysToJalaali((jy: p[0], jm: p[1], jd: p[2]), days);
      return '${d.jy}/${d.jm}/${d.jd}';
    }

    String label(String date) {
      final p = date.split('/').map(int.parse).toList();
      return '${p[2]} ${JALAALI_MONTH_NAMES[p[1] - 1]}';
    }

    test('the nearest one ahead', () {
      final due = nextDueOf({
        'dues': [
          {'date': shifted(-3)},
          {'date': shifted(10)},
          {'date': shifted(5)},
        ],
      }, now: now);
      expect(due!.days, 5);
      expect(due.isLate, isFalse);
      expect(due.text, label(shifted(5)));
    });

    test('else the last one passed, which is late', () {
      final due = nextDueOf({
        'dues': [
          {'date': shifted(-8)},
          {'date': shifted(-2)},
        ],
      }, now: now);
      expect(due!.days, -2);
      expect(due.isLate, isTrue);
    });

    test('a single due saved as an object, and none', () {
      expect(nextDueOf({'dues': {'date': shifted(0)}}, now: now)!.isLate, isTrue);
      expect(nextDueOf({'dues': null}, now: now), isNull);
    });
  });

  group('debt export', () {
    final contacts = [
      {'id': 'c1', 'name': 'علی'},
      {'id': 'c2', 'name': 'رضا', 'isDeleted': true},
    ];
    final debts = [
      {'id': 'd1', 'type': 'claim', 'amount': 1000, 'currency': 'تومان', 'contact': 'c1', 'due': '1405/9/1'},
      {'id': 'd2', 'type': 'debt', 'amount': 50, 'currency': 'تومان', 'contact': 'c2', 'due': '1405/9/2'},
    ];
    final transactions = [
      {
        'id': 't1',
        'type': 'transfer',
        'amount': 300,
        'currency': 'تومان',
        'date': '1405/9/5',
        'resource': {'id': 'w', 'name': 'کیف', 'currency': 'تومان'},
        'destination': {'id': 'c1', 'name': 'علی', 'currency': 'تومان'},
      },
      {
        'id': 't2',
        'type': 'expense',
        'amount': 9,
        'date': '1405/9/6',
        'resource': {'id': 'w'},
      },
    ];

    test('the rows: active contacts only, newest first', () {
      final items = debtExportItems(contacts: contacts, debts: debts, transactionList: transactions);
      expect(items.map((i) => i['key']), ['transaction-t1', 'debt-d1']);
      expect(items.first['contactId'], 'c1');
      expect(items.last['contactName'], 'علی');
    });

    test('picking a contact keeps only their rows', () {
      final items = debtExportItems(
        contacts: [...contacts, {'id': 'c3', 'name': 'سارا'}],
        debts: debts,
        transactionList: transactions,
        selected: [{'id': 'c3', 'name': 'سارا'}],
      );
      expect(items, isEmpty);
    });

    test('the summary, type and amount texts', () {
      final items = debtExportItems(contacts: contacts, debts: debts, transactionList: transactions);
      final exporter = DebtExporter(_toman);
      // the claim record and the transfer to the contact are both claims
      final summary = exporter.getSummary(items);
      expect(summary.totalDebt, 0);
      expect(summary.totalClaim, 1300);
      expect(summary.balance, 1300);
      expect(summary.status, 'طلبکار');
      // a debt record counts as debt
      final withDebt = debtExportItems(
        contacts: contacts,
        debts: [...debts, {'id': 'd3', 'type': 'debt', 'amount': 2000, 'currency': 'تومان', 'contact': 'c1', 'due': '1405/9/3'}],
        transactionList: transactions,
      );
      expect(exporter.getSummary(withDebt).totalDebt, 2000);
      expect(exporter.getSummary(withDebt).status, 'بدهکار');
      expect(exporter.getTypeExpression(items.first), 'پرداختی به علی - طلب');
      expect(exporter.getDateExpression(items.last), 'سررسید در 1405/9/1');
      // a toman row shows in rial once rial is the main currency
      final shown = DebtExporter(_rial).getShownAmount(items.last);
      expect(shown.amount, 10000);
      expect(shown.currency, 'ریال');
    });
  });
}
