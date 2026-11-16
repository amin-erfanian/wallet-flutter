// Port of utilities/get-period-type-filter-range.js (deprecated in Vue,
// kept for the legacy callers). The JS module read lastSalaryTransaction /
// firstTransaction from the transaction store at import time; here the
// caller passes those dates (the transaction store is ported in Phase 5).
import 'jalaali_calculations.dart';
import 'period_context_manager.dart';

DateRangeMap getPeriodTypeFilterRange(
  String? period, {
  String? from,
  String? to,
  int? startDay,
  String? lastSalaryDate,
  String? firstTransactionDate,
  DateTime? now,
}) {
  final startDayValue = startDay ?? 0;

  // For context-based periods, we use the provided date to determine context
  final contextDate = parseJalaaliDate(from) ??
      parseJalaaliDate(getCurrentJalaaliDateTime(now: now))!;

  switch (period) {
    case 'weekly':
      return getWeeklyDateRange(from, startDayValue, now);
    case 'monthly':
      return getMonthlyDateRange(contextDate.jy, contextDate.jm, startDayValue);
    case 'yearly':
      return getYearlyDateRange(contextDate.jy, startDayValue);
    case 'last7Days':
      return getLast7DaysRange(now: now);
    case 'last30Days':
      return getLast30DaysRange(now: now);
    case 'lastSalary':
      return getLastSalaryRange(lastSalaryDate, now: now);
    case 'fromStart':
      return getFromStartRange(firstTransactionDate, now: now);
    case 'customPeriod':
    default:
      return {'from': from, 'to': to};
  }
}
