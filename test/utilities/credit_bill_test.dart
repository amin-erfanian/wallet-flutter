// Port of client/src/test/credit-bill.test.js.
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/utilities/credit_bill_utilities.dart';
import 'package:poolato/utilities/credit_repayment_utilities.dart';
import 'package:poolato/utilities/credit_wallet_utilities.dart';
import 'package:poolato/utilities/rec.dart';
import 'package:poolato/utilities/reminder_utilities.dart';

const int m = 1000000;
const Rec wallet = {
  'id': 'snapp',
  'type': 'credit',
  'currency': 'تومان',
  'credit': {
    'providerKey': 'snapppay',
    'monthly': {'limit': 10 * m},
    'installment': {
      'limit': 20 * m,
      'counts': [3, 4, 6],
    },
  },
};

int _nextId = 0;

Rec monthly(num amount, String date, [Rec rest = const {}]) => {
      'id': 'm${++_nextId}',
      'type': 'expense',
      'category': 'food',
      'resource': 'snapp',
      'resourceType': 'wallet',
      'amount': amount,
      'date': date,
      'credit': {'kind': 'monthly'},
      ...rest,
    };

Rec inInstallments(num amount, String date,
    {required int count, num downPayment = 0, required num each, String dueOn = 'month-start'}) {
  final (:credit, :fee, error: _) = buildPurchasePlan(
      kind: 'installment',
      amount: amount,
      date: date,
      count: count,
      downPayment: downPayment,
      installmentAmount: each,
      dueOn: dueOn);
  return monthly(amount, date, {
    'credit': credit,
    'hasCommission': fee > 0,
    'commissionAmount': fee != 0 ? '$fee' : '',
  });
}

Rec payment(num amount, String date, [Rec rest = const {}]) => {
      'id': 'p${++_nextId}',
      'type': 'transfer',
      'category': 'transfer',
      'resource': 'bank',
      'resourceType': 'wallet',
      'destination': 'snapp',
      'destinationType': 'wallet',
      'amount': amount,
      'date': date,
      ...rest,
    };

CreditBill billOf(CreditStatement statement, String month) => statement.bills.firstWhere((b) => b.month == month);

void main() {
  test('due dates go over the year and stay in short months', () {
    expect(getDueDate('1405/12/20', 1, 5), '1406/1/5');
    expect(getDueDate('1405/6/31', 1, 31), '1405/7/30');
  });

  test('typed amounts', () {
    expect(parseTypedAmount('۲۵۰۰'), '2,500');
    expect(parseTypedAmount(''), '');
    expect(parseTypedAmount('123', 2), isNull);
  });

  group('buildPurchasePlan', () {
    PurchasePlan plan(num amount, {int count = 4, num downPayment = 0, required num each}) => buildPurchasePlan(
        kind: 'installment',
        date: '1405/10/9',
        amount: amount,
        count: count,
        downPayment: downPayment,
        installmentAmount: each);

    test('the down payment is one of the count, the rest is the fee', () {
      final (:credit, :fee, error: _) = plan(8 * m, downPayment: 2 * m, each: 2.25 * m);
      expect(fee, 0.75 * m);
      expect(credit!['installments'], [
        {'dueDate': '1405/11/1', 'amount': 2.25 * m},
        {'dueDate': '1405/12/1', 'amount': 2.25 * m},
        {'dueDate': '1406/1/1', 'amount': 2.25 * m},
      ]);
    });

    test('installments can be due on the purchase’s own day', () {
      final purchase = inInstallments(8 * m, '1405/10/30', count: 4, each: 2 * m, dueOn: 'purchase-day');
      expect([for (final i in purchase['credit']['installments'] as List) i['dueDate']],
          ['1405/11/30', '1405/12/29', '1406/1/30', '1406/2/30']);
    });

    test('rounded parts are no fee and add up to the amount', () {
      final (:credit, :fee, error: _) = plan(100, count: 3, each: 34);
      expect(fee, 0);
      expect([for (final i in credit!['installments'] as List) i['amount']], [34, 34, 32]);
    });

    test('refuses installments that pay back less than the purchase', () {
      expect(plan(8 * m, each: m).error, isNotNull);
      expect(plan(m, downPayment: m, each: 0).error, isNotNull);
    });
  });

  group('getCreditStatement', () {
    final phone = inInstallments(8 * m, '1405/10/9', count: 4, downPayment: 2 * m, each: 2 * m);
    final phoneDown = payment(2 * m, '1405/10/9', {
      'credit': {'purchaseId': phone['id']},
    });
    final headphones = inInstallments(2.25 * m, '1405/10/12', count: 3, each: 0.75 * m);
    final food = [monthly(1.5 * m, '1405/10/3'), monthly(0.5 * m, '1405/10/28')];
    final all = [...food, phone, phoneDown, headphones];

    test('one bill a month: its purchases and the installments due', () {
      final statement = getCreditStatement(wallet, all);
      final bill = billOf(statement, '1405/11');
      expect(bill.remaining, 4.75 * m);
      expect(bill.dueDate, '1405/11/1');
      expect([for (final line in getBillLines(bill)) line.amount], [2 * m, 2 * m, 0.75 * m]);
      expect(billOf(statement, '1405/12').remaining, 2.75 * m);
      expect(statement.kinds['monthly']!.remaining, 8 * m);
      expect(statement.kinds['installment']!.remaining, 11.75 * m);
    });

    test('a bill is due with its first unpaid part', () {
      final mixed = [food[0], inInstallments(3 * m, '1405/10/12', count: 3, each: m, dueOn: 'purchase-day')];
      expect(billOf(getCreditStatement(wallet, mixed), '1405/11').dueDate, '1405/11/1');
      final partly = getCreditStatement(wallet, [...mixed, payment(1.5 * m, '1405/11/1')]);
      expect(billOf(partly, '1405/11').dueDate, '1405/11/12');
    });

    test('a purchase saved with an old settlement day is due on the 1st', () {
      final credit = {...headphones['credit'] as Map}..remove('dueOn');
      final old = <String, dynamic>{
        ...headphones,
        'credit': {
          ...credit,
          'installments': [
            for (final i in credit['installments'] as List)
              {...i as Map, 'dueDate': '${i['dueDate']}'.replaceFirst(RegExp(r'1$'), '5')},
          ],
        },
      };
      expect(getCreditStatement(wallet, [old]).bills.first.dueDate, '1405/11/1');
    });

    test('a payment goes to the oldest bill, a part of it leaves the rest', () {
      final partly = getUnpaidBills(getCreditStatement(wallet, [...all, payment(4 * m, '1405/11/2')])).first;
      expect((partly.month, partly.paid, partly.remaining), ('1405/11', 4 * m, 0.75 * m));

      final paid = getCreditStatement(wallet, [...all, payment(4.75 * m, '1405/11/2')]);
      expect(getUnpaidBills(paid).first.month, '1405/12');
      expect([for (final p in paid.purchases) (p.paidCount, p.count)], [(1, 3), (1, 3)]);
    });

    test('a down payment is its own purchase’s, whatever is older', () {
      expect(getCreditStatement(wallet, all).kinds['monthly']!.used, 2 * m);
      // its transfer deleted: it joins the first bill
      final without = getCreditStatement(wallet, all.where((t) => t['id'] != phoneDown['id']));
      expect(billOf(without, '1405/11').remaining, 6.75 * m);
    });

    test('deleting or editing a purchase corrects the bill', () {
      final deleted = getCreditStatement(wallet, [
        {...food[0], 'isDeleted': true},
        food[1],
      ]);
      expect(deleted.owed, 0.5 * m);
      // changed without its plan, by an older version of the app
      final changed = getCreditStatement(wallet, [
        {...headphones, 'amount': 3 * m},
      ]);
      expect(changed.owed, 3 * m);
    });

    test('paying it all, fee included, leaves nothing', () {
      final withFee = inInstallments(8 * m, '1405/10/9', count: 4, downPayment: 2 * m, each: 2.25 * m);
      final statement = getCreditStatement(wallet, [
        withFee,
        payment(2 * m, '1405/10/9', {
          'credit': {'purchaseId': withFee['id']},
        }),
        for (final month in [11, 12]) payment(2.25 * m, '1405/$month/2'),
        payment(2.5 * m, '1406/1/2'),
      ]);
      expect(statement.owed, 0);
      expect(statement.overpaid, 0.25 * m);
      expect(statement.purchases.first.next, isNull);
    });

    test('what was owed before the wallet was added is due from next month', () {
      final statement = getCreditStatement({
        ...wallet,
        'credit': {
          ...wallet['credit'] as Map<String, Object?>,
          'opening': {'date': '1405/10/9', 'monthly': m, 'installment': 100, 'installmentsCount': 3},
        },
      }, []);
      expect(statement.owed, m + 100);
      expect([for (final bill in statement.bills) bill.month], ['1405/11', '1405/12', '1406/1']);
    });
  });

  test('monthly debt a wallet is added with can be due by its purchase date', () {
    final bills = getCreditStatement({
      ...wallet,
      'credit': {
        ...wallet['credit'] as Map<String, Object?>,
        'opening': {
          'date': '1405/10/9',
          'monthly': m,
          'monthlyDate': '1405/9/20',
          'installment': 0,
          'installmentsCount': 0,
        },
      },
    }, [monthly(2 * m, '1405/9/25')]).bills;
    expect(bills.single.dueDate, '1405/10/1');
    expect([for (final line in getBillLines(bills.single)) (line.dueDate, line.amount)],
        [('1405/10/1', 2 * m), ('1405/10/20', m)]);
  });

  group('a purchase being saved', () {
    const bank = {'id': 'bank', 'currency': 'تومان'};
    CreditPurchaseFields save(Rec? source) => getCreditPurchaseFields(
          {'resource': wallet, 'amount': '80,000,000', 'date': '1405/10/9'},
          CreditRepayment(
            walletId: 'snapp',
            kind: 'installment',
            count: 4,
            downPayment: '20,000,000',
            installmentAmount: '22,500,000',
            source: source,
          ),
          (rial) => rial / 10,
        );

    test('is in the wallet’s unit, the fee as its commission', () {
      final (:fields, :source, error: _) = save(bank);
      expect(source, bank);
      expect(fields['commissionAmount'], '750,000');
      expect(fields['credit']['downPayment'], 2 * m);
      expect(fields['credit']['installments'][0]['amount'], 2.25 * m);
    });

    test('needs a wallet of the same unit for its down payment', () {
      expect(save(null).error, isNotNull);
      expect(save({'id': 'b', 'currency': 'ریال'}).error, isNotNull);
    });
  });

  test('reminders fire for each unpaid bill, and none once it is paid', () {
    // 1405/10/9 to 35 days later
    final window = (from: DateTime(2026, 12, 30), to: DateTime(2027, 2, 3));
    final reminders = [
      <String, dynamic>{'id': 'r', 'offsetDays': 1, 'time': '21:00'},
    ];
    final purchase = monthly(m, '1405/10/9');

    final occurrences = getCreditReminderOccurrences(getCreditStatement(wallet, [purchase]), reminders, window);
    // 30 Dey, a day before 1 Bahman
    expect(occurrences.single.fireAt, DateTime(2027, 1, 20, 21));
    expect(
      getCreditReminderOccurrences(
          getCreditStatement(wallet, [purchase, payment(m, '1405/10/20')]), reminders, window),
      isEmpty,
    );
  });
}
