// Port of utilities/loan-overview.utilities.js: a loan in numbers, for its
// card and its page.
import '../libs/jalaali.dart' as jalaali;
import 'data_convertor_utilities.dart';
import 'jalaali_calculations.dart';
import 'js_values.dart';
import 'loan_schedule_utilities.dart';

int _toDayNumber(String date) {
  final p = [for (final n in jalaali.splitJalaali(date)) n ?? 0];
  final g = jalaali.toGregorian(p[0], p[1], p[2]);
  return DateTime.utc(g.gy, g.gm, g.gd).millisecondsSinceEpoch ~/ 86400000;
}

/// Whole days from today to a jalaali date: negative once it has passed.
int daysFromToday(String date, {DateTime? now}) =>
    _toDayNumber(date) - _toDayNumber(getCurrentJalaaliDateTime(now: now));

num _toNumber(Object? amount) {
  final n = jsNumber(removeCommas(amount));
  return n.isNaN ? 0 : n;
}

/// One installment of a loan (getLoanInstallments).
class LoanInstallment {
  const LoanInstallment({
    required this.number,
    required this.date,
    required this.amount,
    required this.isPaid,
    required this.paidAt,
    required this.transactionId,
    required this.days,
    required this.status,
  });

  final int number;
  final String date;

  /// its own amount, else the loan's (as stored, maybe with commas)
  final Object? amount;
  final bool isPaid;
  final Object? paidAt;
  final Object? transactionId;

  /// from today
  final int days;

  /// 'paid' | 'overdue' | 'today' | 'upcoming'
  final String status;
}

/// Every installment of the loan, in order.
List<LoanInstallment> getLoanInstallments(Map<String, dynamic> loan, {DateTime? now}) {
  final countNumber = jsNumber(loan['totalPaymentsCount']);
  final count = countNumber.isNaN ? 0 : countNumber.toInt();
  final paid = {for (final n in (loan['paidPayments'] as List? ?? const [])) n is num ? n.toInt() : n};
  final details = <Object?, Map>{
    for (final d in (loan['installments'] as List? ?? const []))
      if (d is Map) (d['number'] is num ? (d['number'] as num).toInt() : d['number']): d,
  };

  return [
    for (var index = 0; index < count; index++)
      () {
        final number = index + 1;
        final detail = details[number] ?? const {};
        final date = getInstallmentDate(loan, number);
        final days = daysFromToday(date, now: now);
        final isPaid = paid.contains(number);
        var status = 'upcoming';
        if (isPaid) {
          status = 'paid';
        } else if (days < 0) {
          status = 'overdue';
        } else if (days == 0) {
          status = 'today';
        }
        return LoanInstallment(
          number: number,
          date: date,
          amount: jsTruthy(detail['amount']) ? detail['amount'] : loan['amount'],
          isPaid: isPaid,
          paidAt: detail['paidAt'],
          transactionId: detail['transactionId'],
          days: days,
          status: status,
        );
      }(),
  ];
}

const Map<String, String> _periodAdjectives = {
  'day': 'روزانه',
  'week': 'هفتگی',
  'month': 'ماهانه',
  'year': 'سالانه',
};

/// "قسط ماهانه", or "قسط هر ۳ ماه" when it repeats every few units.
String getInstallmentLabel(Map<String, dynamic> loan) {
  final paymentPeriod = loan['paymentPeriod'] as Map?;
  final everyNumber = jsNumber(paymentPeriod?['every']);
  final every = everyNumber.isNaN || everyNumber == 0 ? 1 : jsNum(everyNumber);
  final period = paymentPeriod?['period'] as Map? ?? const {};
  if (every == 1 && _periodAdjectives.containsKey(period['value'])) {
    return 'قسط ${_periodAdjectives[period['value']]}';
  }
  return 'قسط هر $every ${jsTruthy(period['name']) ? period['name'] : 'ماه'}';
}

/// The pill telling where the loan stands.
typedef LoanStatusPill = ({String text, String tone});

/// The pill from the loan's first unpaid installment.
LoanStatusPill getLoanStatusPill(LoanInstallment? nextUnpaid) {
  if (nextUnpaid == null) return (text: 'تسویه شد', tone: 'success');
  if (nextUnpaid.status == 'overdue') return (text: '${-nextUnpaid.days} روز دیرکرد', tone: 'error');
  if (nextUnpaid.status == 'today') return (text: 'سررسید امروز', tone: 'info');
  return (text: '${nextUnpaid.days} روز دیگر', tone: 'neutral');
}

/// The loan in numbers (summarizeLoan).
class LoanSummary {
  const LoanSummary({
    required this.installments,
    required this.totalCount,
    required this.paidCount,
    required this.remainingCount,
    required this.percent,
    required this.totalAmount,
    required this.paidAmount,
    required this.remainingAmount,
    required this.nextUnpaid,
    required this.isFinished,
    required this.statusPill,
  });

  final List<LoanInstallment> installments;
  final int totalCount;
  final int paidCount;
  final int remainingCount;
  final int percent;
  final num totalAmount;
  final num paidAmount;
  final num remainingAmount;
  final LoanInstallment? nextUnpaid;
  final bool isFinished;
  final LoanStatusPill statusPill;
}

LoanSummary summarizeLoan(Map<String, dynamic> loan, {DateTime? now}) {
  final installments = getLoanInstallments(loan, now: now);
  final paidInstallments = installments.where((i) => i.isPaid).toList();
  final unpaidInstallments = installments.where((i) => !i.isPaid).toList();
  final nextUnpaid = unpaidInstallments.isEmpty ? null : unpaidInstallments.first;

  num sum(List<LoanInstallment> list) => list.fold<num>(0, (total, i) => total + _toNumber(i.amount));

  return LoanSummary(
    installments: installments,
    totalCount: installments.length,
    paidCount: paidInstallments.length,
    remainingCount: unpaidInstallments.length,
    percent: installments.isEmpty ? 0 : jsRound(paidInstallments.length / installments.length * 100).toInt(),
    totalAmount: jsNum(sum(installments)),
    paidAmount: jsNum(sum(paidInstallments)),
    remainingAmount: jsNum(sum(unpaidInstallments)),
    nextUnpaid: nextUnpaid,
    isFinished: nextUnpaid == null && installments.isNotEmpty,
    statusPill: getLoanStatusPill(nextUnpaid),
  );
}
