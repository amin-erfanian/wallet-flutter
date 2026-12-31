// Port of utilities/credit-bill.utilities.js.
//
// A credit wallet (resource.type 'credit') has no money in it: its balance is
// what's owed to the service, as a negative number, moved by its transactions
// like any other wallet's.
//
// - a purchase is one expense on the wallet. How it's paid back is on the
//   transaction itself, as `credit`:
//     { kind: 'monthly' }
//     { kind: 'installment', count, dueOn, downPayment, installmentAmount,
//       installments: [{ dueDate, amount }] }
// - paying the service is a transfer into the wallet. One with
//   `credit: { purchaseId }` is that purchase's down payment.
//
// Bills are never stored: they're worked out here, so editing or deleting a
// transaction corrects them.
import 'dart:math' as math;

import '../constants/credit_wallets.dart';
import '../libs/jalaali.dart' show jalaaliMonthLength;
import '../modules/balance_ledger/balance_ledger.dart' show getBalanceEffects, roundBalance;
import 'credit_wallet_utilities.dart';
import 'get_formatted_date.dart' show jalaaliDateKey;
import 'js_array.dart';
import 'js_values.dart';
import 'rec.dart';

num _number(Object? value) {
  final n = jsNumber(value);
  return n.isNaN ? 0 : jsNum(n);
}

/// A day of the month [months] after a date's; the 31st is a short month's
/// last.
String getDueDate(String date, int months, int day) {
  final p = getMonthStart(date, months).split('/').map(int.parse).toList();
  return '${p[0]}/${p[1]}/${math.min(day, jalaaliMonthLength(p[0], p[1]))}';
}

int _dayOf(String date) => int.parse(date.split('/')[2]);

/// When something bought on [date] and paid at once, the month after, is due.
String getMonthlyDueDate(String date, String? dueOn) =>
    getDueDate(date, 1, dueOn == dueOnPurchaseDay ? _dayOf(date) : 1);

String _toMonthKey(String date) => date.split('/').take(2).map(int.parse).join('/');

/// Installments left to pay after the purchase: the down payment is one of
/// the count.
int getInstallmentsCount(int count, num downPayment) => math.max(1, downPayment != 0 ? count - 1 : count);

/// How a purchase will be paid back: the transaction's `credit` and [fee],
/// what's paid over the purchase's amount; or an [error].
typedef PurchasePlan = ({Rec? credit, num fee, String? error});

PurchasePlan _refused(String error) => (credit: null, fee: 0, error: error);

/// From the purchase form's choices. All amounts are in one unit.
PurchasePlan buildPurchasePlan({
  required String kind,
  int count = 1,
  num downPayment = 0,
  num installmentAmount = 0,
  required num amount,
  required String date,
  String dueOn = dueOnMonthStart,
}) {
  if (kind == creditMonthly) return (credit: {'kind': kind}, fee: 0, error: null);

  if (downPayment >= amount) return _refused('پیش‌پرداخت باید کمتر از مبلغ خرید باشد.');
  if (installmentAmount == 0) return _refused('مبلغ هر قسط را وارد کنید.');

  final length = getInstallmentsCount(count, downPayment);
  final extra = downPayment + installmentAmount * length - amount;
  // equal parts are rounded by less than one unit each, which isn't a fee
  if (extra < -count) return _refused('مجموع پرداخت‌ها کمتر از مبلغ خرید است.');
  final num fee = extra > count ? jsNum(extra) : 0;

  // the last one takes the rounding, so they add up to exactly what's owed
  final others = installmentAmount * (length - 1);
  final last = jsNum(amount + fee - downPayment - others);
  final dueDay = dueOn == dueOnPurchaseDay ? _dayOf(date) : 1;
  return (
    credit: {
      'kind': kind,
      'count': count,
      'dueOn': dueOn,
      'downPayment': downPayment,
      'installmentAmount': installmentAmount,
      'installments': [
        for (var i = 0; i < length; i++)
          <String, dynamic>{
            'dueDate': getDueDate(date, i + 1, dueDay),
            'amount': i == length - 1 ? last : installmentAmount,
          },
      ],
    },
    fee: fee,
    error: null,
  );
}

/// The plan's amounts through [convert], e.g. to the wallet's own unit.
Rec? convertPurchaseCredit(Rec? credit, num Function(num value) convert) {
  if (credit?['kind'] != creditInstallment) return credit;
  return {
    ...credit!,
    'downPayment': convert(_number(credit['downPayment'])),
    'installmentAmount': convert(_number(credit['installmentAmount'])),
    'installments': [
      for (final installment in credit['installments'] as List)
        <String, dynamic>{...(installment as Map), 'amount': convert(_number(installment['amount']))},
    ],
  };
}

/// What was already owed when the wallet was added.
num getOpeningDebt(Object? credit) {
  final opening = credit is Map ? credit['opening'] : null;
  if (opening is! Map) return 0;
  return _number(opening['monthly']) + _number(opening['installment']);
}

num _walletDelta(Rec transaction, Object? walletId) => getBalanceEffects(transaction)
    .fold<num>(0, (sum, effect) => effect.id == walletId ? sum + effect.delta : sum);

String _purchaseTitle(Rec transaction) {
  final description = '${transaction['description'] ?? ''}'.trim();
  if (description.isNotEmpty) return description;
  final category = transaction['category'];
  final name = category is Map ? category['name'] : null;
  return jsTruthy(name) ? '$name' : 'خرید';
}

class _Purchase {
  const _Purchase({
    required this.id,
    required this.title,
    required this.date,
    required this.createdAt,
    required this.total,
    required this.credit,
    this.isOpening = false,
  });

  final Object? id;
  final String title;
  final String date;
  final String createdAt;
  final num total;
  final Map credit;
  final bool isOpening;
}

/// One payment of a purchase: [number] of [count], 0 for a down payment.
class CreditPart {
  CreditPart._(_Purchase purchase,
      {required this.kind, required this.number, required this.count, required this.amount, required this.dueDate})
      : purchaseId = purchase.id,
        title = purchase.title,
        date = purchase.date,
        createdAt = purchase.createdAt;

  final Object? purchaseId;
  final String title;
  final String date;
  final String createdAt;
  final String kind;
  final int number;
  final int count;
  final String dueDate;
  num amount;
  num paid = 0;

  bool get isPaid => paid >= amount;
}

/// Everything due in one month.
class CreditBill {
  const CreditBill({
    required this.month,
    required this.dueDate,
    required this.parts,
    required this.amount,
    required this.paid,
    required this.remaining,
  });

  /// 'jy/jm'
  final String month;

  /// Its first unpaid part's.
  final String dueDate;
  final List<CreditPart> parts;
  final num amount;
  final num paid;
  final num remaining;
}

/// A purchase in installments, and how far it's paid back.
class CreditPurchase {
  const CreditPurchase({
    required this.id,
    required this.title,
    required this.date,
    required this.createdAt,
    required this.total,
    required this.isOpening,
    required this.count,
    required this.paidCount,
    required this.remaining,
    required this.next,
  });

  final Object? id;
  final String title;
  final String date;
  final String createdAt;
  final num total;

  /// Owed from before the wallet was added: it has no transaction.
  final bool isOpening;
  final int count;
  final int paidCount;
  final num remaining;

  /// The first installment that isn't paid, null once it's settled.
  final CreditPart? next;
}

typedef CreditLimit = ({num limit, num used, num remaining});

class CreditStatement {
  const CreditStatement({
    required this.kinds,
    required this.bills,
    required this.purchases,
    required this.owed,
    required this.overpaid,
  });

  /// By kind, null when the wallet lacks it.
  final Map<String, CreditLimit?> kinds;

  /// One per month, oldest first.
  final List<CreditBill> bills;

  /// The installment ones, newest first.
  final List<CreditPurchase> purchases;
  final num owed;
  final num overpaid;
}

// A purchase split into what's due when. The transaction's own amount is
// what's owed: one changed without its plan (an older version of the app)
// still adds up, in the last installment.
List<CreditPart> _splitPurchase(_Purchase purchase) {
  final credit = purchase.credit;
  final installments = credit['installments'];
  if (credit['kind'] != creditInstallment || installments is! List || installments.isEmpty) {
    return [
      CreditPart._(
        purchase,
        kind: '${credit['kind'] ?? creditMonthly}',
        number: 1,
        count: 1,
        amount: purchase.total,
        dueDate: getMonthlyDueDate(purchase.date, credit['dueOn'] as String?),
      ),
    ];
  }

  // one saved before dueOn has its wallet's old settlement day in its dates
  String dueDateOf(Object? installment) {
    final date = '${(installment as Map)['dueDate']}';
    return credit['dueOn'] == null ? getMonthStart(date, 0) : date;
  }

  final count = installments.length;
  final downPayment = math.min(_number(credit['downPayment']), purchase.total);
  var rest = roundBalance(purchase.total - downPayment);

  final parts = <CreditPart>[];
  // paid at the purchase; if its transfer is deleted, it joins the first bill
  if (downPayment != 0) {
    parts.add(CreditPart._(
      purchase,
      kind: creditInstallment,
      number: 0,
      count: count,
      amount: downPayment,
      dueDate: dueDateOf(installments.first),
    ));
  }
  for (var i = 0; i < count; i++) {
    final installment = installments[i] as Map;
    final amount = i == count - 1 ? rest : math.min(rest, _number(installment['amount']));
    rest = roundBalance(rest - amount);
    parts.add(CreditPart._(
      purchase,
      kind: creditInstallment,
      number: i + 1,
      count: count,
      amount: amount,
      dueDate: dueDateOf(installment),
    ));
  }
  return parts;
}

List<_Purchase> _openingPurchases(Map credit) {
  final opening = credit['opening'];
  if (opening is! Map) return [];
  final date = '${opening['date']}';
  final monthly = _number(opening['monthly']);
  final installment = _number(opening['installment']);
  final purchases = <_Purchase>[];

  if (monthly != 0) {
    final monthlyDate = opening['monthlyDate'];
    final hasOwnDate = jsTruthy(monthlyDate);
    purchases.add(_Purchase(
      id: 'opening-monthly',
      title: 'خریدهای قبلی',
      date: hasOwnDate ? '$monthlyDate' : date,
      createdAt: '',
      isOpening: true,
      total: monthly,
      credit: {'kind': creditMonthly, 'dueOn': hasOwnDate ? dueOnPurchaseDay : dueOnMonthStart},
    ));
  }
  // only in wallets added when the form still asked for it
  if (installment != 0) {
    final count = math.max(1, creditInt(opening['installmentsCount'], 1));
    final plan = buildPurchasePlan(
      kind: creditInstallment,
      count: count,
      installmentAmount: math.max(1, (installment / count).floor()),
      amount: installment,
      date: date,
    );
    purchases.add(_Purchase(
      id: 'opening-installment',
      title: 'اقساط قبلی',
      date: date,
      createdAt: '',
      isOpening: true,
      total: installment,
      credit: plan.credit ?? const {'kind': creditInstallment},
    ));
  }
  return purchases;
}

// pays the parts in order; what's left of the amount
num _pay(Iterable<CreditPart> parts, num amount) {
  var left = amount;
  for (final part in parts) {
    if (left <= 0) break;
    final share = math.min(left, roundBalance(part.amount - part.paid));
    part.paid = roundBalance(part.paid + share);
    left = roundBalance(left - share);
  }
  return left;
}

num _unpaidOf(Iterable<CreditPart> parts) =>
    roundBalance(parts.fold<num>(0, (sum, part) => sum + part.amount - part.paid));
num _amountOf(Iterable<CreditPart> parts) => roundBalance(parts.fold<num>(0, (sum, part) => sum + part.amount));

int _compareParts(CreditPart a, CreditPart b) {
  final byDue = jalaaliDateKey(a.dueDate) - jalaaliDateKey(b.dueDate);
  if (byDue != 0) return byDue;
  final byDate = jalaaliDateKey(a.date) - jalaaliDateKey(b.date);
  if (byDate != 0) return byDate;
  final byCreation = a.createdAt.compareTo(b.createdAt);
  return byCreation != 0 ? byCreation : a.number - b.number;
}

/// Everything about a credit wallet that follows from its transactions
/// (stored or populated ones, of any wallet). Payments go to the oldest due
/// first, a down payment to its own purchase.
CreditStatement getCreditStatement(Rec wallet, Iterable<Rec> transactions) {
  final credit = wallet['credit'] as Map;
  final kindsOfWallet = getCreditKinds(credit);
  final defaultKind = kindsOfWallet.isEmpty ? creditMonthly : kindsOfWallet.first;

  final purchases = _openingPurchases(credit);
  final payments = <({num amount, Object? purchaseId})>[];
  for (final transaction in transactions) {
    final delta = _walletDelta(transaction, wallet['id']);
    final own = transaction['credit'];
    if (delta > 0) {
      payments.add((amount: delta, purchaseId: own is Map ? own['purchaseId'] : null));
    } else if (delta < 0) {
      purchases.add(_Purchase(
        id: transaction['id'],
        title: _purchaseTitle(transaction),
        date: '${transaction['date']}',
        createdAt: '${transaction['createdAt'] ?? ''}',
        total: -delta,
        credit: own is Map && jsTruthy(own['kind']) ? own : {'kind': defaultKind},
      ));
    }
  }

  final partsByPurchase = {for (final purchase in purchases) purchase.id: _splitPurchase(purchase)};
  final parts = jsSorted(partsByPurchase.values.expand((own) => own), _compareParts);

  // down payments first, so the pool doesn't cover them
  num pool = 0;
  for (final payment in payments) {
    final own = partsByPurchase[payment.purchaseId] ?? const <CreditPart>[];
    pool += _pay(own.where((part) => part.number == 0), payment.amount);
  }
  // a down payment paid at the purchase isn't part of any bill
  for (final part in parts) {
    if (part.number > 0) continue;
    part.amount = roundBalance(part.amount - part.paid);
    part.paid = 0;
  }
  final overpaid = _pay(parts, roundBalance(pool));

  final byMonth = <String, List<CreditPart>>{};
  for (final part in parts) {
    byMonth.putIfAbsent(_toMonthKey(part.dueDate), () => []).add(part);
  }

  return CreditStatement(
    kinds: {
      for (final kind in creditKinds)
        kind: () {
          final own = credit[kind];
          if (own is! Map) return null;
          final used = _unpaidOf(parts.where((part) => part.kind == kind));
          final limit = _number(own['limit']);
          return (limit: limit, used: used, remaining: roundBalance(limit - used));
        }(),
    },
    bills: [
      for (final MapEntry(key: month, value: monthParts) in byMonth.entries)
        CreditBill(
          month: month,
          dueDate: monthParts.firstWhere((part) => !part.isPaid, orElse: () => monthParts.first).dueDate,
          parts: monthParts,
          amount: _amountOf(monthParts),
          paid: roundBalance(_amountOf(monthParts) - _unpaidOf(monthParts)),
          remaining: _unpaidOf(monthParts),
        ),
    ],
    purchases: jsSorted([
      for (final purchase in purchases)
        if (purchase.credit['kind'] == creditInstallment)
          () {
            final own = partsByPurchase[purchase.id]!;
            final installments = [for (final part in own) if (part.number > 0) part];
            return CreditPurchase(
              id: purchase.id,
              title: purchase.title,
              date: purchase.date,
              createdAt: purchase.createdAt,
              total: purchase.total,
              isOpening: purchase.isOpening,
              count: installments.length,
              paidCount: installments.where((part) => part.isPaid).length,
              remaining: _unpaidOf(own),
              next: installments.where((part) => !part.isPaid).firstOrNull,
            );
          }(),
    ], (a, b) {
      final byDate = jalaaliDateKey(b.date) - jalaaliDateKey(a.date);
      return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
    }),
    owed: _unpaidOf(parts),
    overpaid: overpaid,
  );
}

/// The bills with something left to pay, oldest first.
List<CreditBill> getUnpaidBills(CreditStatement? statement) => [
      for (final bill in statement?.bills ?? const <CreditBill>[])
        if (bill.remaining > 0) bill,
    ];

/// Days until the bill's due date, negative once it's late.
int getBillDaysLeft(CreditBill bill, String today) => getDaysBetween(today, bill.dueDate);

/// A line of a bill: the [month]'s [count] purchases, or installment
/// [number] of [count] of the purchase [title].
typedef CreditBillLine = ({
  String kind,
  String title,
  String month,
  int number,
  int count,
  num amount,
  String dueDate,
});

/// A bill's breakdown: the month's purchases as one line for each day
/// they're due, and a line for each installment (a down payment that's still
/// owed is one too).
List<CreditBillLine> getBillLines(CreditBill bill) {
  final monthly = <String, List<CreditPart>>{};
  for (final part in bill.parts) {
    if (part.kind == creditMonthly) monthly.putIfAbsent(part.dueDate, () => []).add(part);
  }
  return [
    for (final MapEntry(key: dueDate, value: parts) in monthly.entries)
      (
        kind: creditMonthly,
        title: '',
        // the month they were made in
        month: _toMonthKey(getMonthStart('${bill.month}/1', -1)),
        number: 0,
        count: parts.length,
        amount: _amountOf(parts),
        dueDate: dueDate,
      ),
    for (final part in bill.parts)
      if (part.kind == creditInstallment && part.amount != 0)
        (
          kind: creditInstallment,
          title: part.title,
          month: '',
          number: part.number,
          count: part.count,
          amount: part.amount,
          dueDate: part.dueDate,
        ),
  ];
}
