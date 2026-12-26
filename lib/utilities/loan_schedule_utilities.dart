// Port of utilities/loan-schedule.utilities.js.
import '../libs/jalaali.dart' as jalaali;
import 'js_values.dart';

List<int> _parseJalaali(String date) => [for (final n in jalaali.splitJalaali(date)) n ?? 0];

/// The due date of a loan's installment number [n] (1 for the first), as
/// "jy/jm/jd". Repeats every paymentPeriod.every days, weeks, months or years
/// from firstPayDate. Months and years keep the first installment's day,
/// moved back to the last day of a shorter month (31 → 30 in مهر).
String getInstallmentDate(Map<String, dynamic> loan, int n) {
  final parts = _parseJalaali('${loan['firstPayDate'] ?? ''}');
  final jy = parts[0], jm = parts[1], jd = parts[2];
  final paymentPeriod = loan['paymentPeriod'] as Map?;
  final everyNumber = jsNumber(paymentPeriod?['every']);
  final every = (everyNumber.isNaN || everyNumber == 0 ? 1 : everyNumber).toInt().clamp(1, 1 << 30);
  final unitValue = (paymentPeriod?['period'] as Map?)?['value'];
  final unit = jsTruthy(unitValue) ? '$unitValue' : 'month';
  final steps = (n - 1) * every;

  if (unit == 'day' || unit == 'week') {
    final days = unit == 'week' ? steps * 7 : steps;
    final g = jalaali.toGregorian(jy, jm, jd);
    // noon, so a daylight-saving hour can't move it to another day
    final date = DateTime(g.gy, g.gm, g.gd + days, 12);
    final next = jalaali.toJalaali(date);
    return '${next.jy}/${next.jm}/${next.jd}';
  }

  final months = unit == 'year' ? steps * 12 : steps;
  final monthIndex = jm - 1 + months;
  final year = jy + (monthIndex / 12).floor();
  final month = (monthIndex % 12) + 1;
  final length = jalaali.jalaaliMonthLength(year, month);
  final day = jd < length ? jd : length;
  return '$year/$month/$day';
}

/// The due date of the loan's last installment, or '' without a count.
String getLastInstallmentDate(Map<String, dynamic> loan) {
  final count = jsNumber(loan['totalPaymentsCount']);
  if (!jsTruthy(loan['firstPayDate']) || count.isNaN || count == 0) return '';
  return getInstallmentDate(loan, count.toInt());
}
