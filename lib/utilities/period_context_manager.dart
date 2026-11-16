// Port of utilities/period-context-manager.js.
// Contexts and ranges stay JSON-like Maps (they are persisted in the filter
// store exactly like the Pinia state). A range is `{'from': ..., 'to': ...}`;
// `from` can be `false` for lastSalary without a salary, as in JS.
import '../libs/jalaali.dart' as jalaali;
import '../libs/jalaali.dart' show JalaaliDate;
import 'jalaali_calculations.dart';

typedef DateRangeMap = Map<String, Object?>;

String _format(JalaaliDate d) => '${d.jy}/${d.jm}/${d.jd}';

JalaaliDate? parseJalaaliDate(String? dateString) {
  if (dateString == null || dateString.isEmpty) return null;
  final p = jalaali.splitJalaali(dateString);
  return (jy: p[0]!, jm: p[1]!, jd: p[2]!);
}

Map<String, dynamic> initializePeriodContexts({DateTime? now}) {
  final today = parseJalaaliDate(getCurrentJalaaliDateTime(now: now))!;
  final jy = today.jy, jm = today.jm;

  return {
    'contextYear': jy,
    'contextMonth': jm,
    'yearlyContext': {'year': jy, 'startDayOffset': 0},
    'monthlyContext': {'month': jm, 'startDayOffset': 0},
    'weeklyContext': {
      'weekStartDate': initializeWeeklyContextForMonth(jy, jm),
      'startDayOffset': 0,
    },
    'last7Days': {'date': null},
    'last30Days': {'date': null},
    'lastSalary': {'date': null},
    'fromStart': {'date': null},
    'customPeriod': {'from': null, 'to': null},
  };
}

DateRangeMap getYearlyDateRange(int contextYear, [int startDayOffset = 0]) {
  final a = getJalaaliYearLength(contextYear) - 1;
  final normalizedStartDay = a < startDayOffset ? a : startDayOffset;
  final b = getJalaaliYearLength(contextYear + 1) - 1;
  final normalizedEndDay = b < startDayOffset - 1 ? b : startDayOffset - 1;

  final fromDate =
      addDaysToJalaali((jy: contextYear, jm: 1, jd: 1), normalizedStartDay);
  final toDate =
      addDaysToJalaali((jy: contextYear + 1, jm: 1, jd: 1), normalizedEndDay);

  return {'from': _format(fromDate), 'to': _format(toDate)};
}

DateRangeMap getMonthlyDateRange(int contextYear, int month,
    [int startDayOffset = 0]) {
  final thisMonthLength = jalaali.jalaaliMonthLength(contextYear, month);
  final normalizedStartDay = startDayOffset + 1 < thisMonthLength
      ? startDayOffset + 1
      : thisMonthLength;

  final from =
      '$contextYear/$month/${normalizedStartDay == 0 ? 1 : normalizedStartDay}';

  final nextMonth = month == 12 ? 1 : month + 1;
  final nextMonthYear = month == 12 ? contextYear + 1 : contextYear;
  final nextMonthLength = jalaali.jalaaliMonthLength(nextMonthYear, nextMonth);

  final to = startDayOffset != 0
      ? '$nextMonthYear/$nextMonth/${startDayOffset < nextMonthLength ? startDayOffset : nextMonthLength}'
      : '$contextYear/$month/$thisMonthLength';

  return {'from': from, 'to': to};
}

DateRangeMap getWeeklyDateRange(String? weekStartDate,
    [int startDayOffset = 0, DateTime? now]) {
  final parsedDate = parseJalaaliDate(weekStartDate);
  if (parsedDate == null) {
    final today = parseJalaaliDate(getCurrentJalaaliDateTime(now: now))!;
    final currentSaturday = getFirstDayOfJalaaliWeek(today);
    final start = addDaysToJalaali(currentSaturday, startDayOffset);
    final end = addDaysToJalaali(start, 6);
    return {'from': _format(start), 'to': _format(end)};
  }

  final start = addDaysToJalaali(parsedDate, startDayOffset);
  final end = addDaysToJalaali(start, 6);
  return {'from': _format(start), 'to': _format(end)};
}

DateRangeMap getLast7DaysRange({DateTime? now}) {
  final today = parseJalaaliDate(getCurrentJalaaliDateTime(now: now))!;
  return {
    'from': _format(addDaysToJalaali(today, -7)),
    'to': _format(today),
  };
}

DateRangeMap getLast30DaysRange({DateTime? now}) {
  final today = parseJalaaliDate(getCurrentJalaaliDateTime(now: now))!;
  return {
    'from': _format(addDaysToJalaali(today, -30)),
    'to': _format(today),
  };
}

DateRangeMap getLastSalaryRange(String? lastSalaryDate, {DateTime? now}) {
  return {
    'from': (lastSalaryDate == null || lastSalaryDate.isEmpty)
        ? false
        : lastSalaryDate,
    'to': getCurrentJalaaliDateTime(now: now),
  };
}

DateRangeMap getFromStartRange(String? firstTransactionDate, {DateTime? now}) {
  return {
    'from': (firstTransactionDate == null || firstTransactionDate.isEmpty)
        ? '1300/01/01'
        : firstTransactionDate,
    'to': getCurrentJalaaliDateTime(now: now),
  };
}

DateRangeMap getDefaultCustomPeriodRange({DateTime? now}) {
  final today = getCurrentJalaaliDateTime(now: now);
  final jy = parseJalaaliDate(today)!.jy;
  return {
    'from': '$jy/01/01', // First day of current year
    'to': today,
  };
}

int shiftYearlyContext(int currentYear, String direction) =>
    direction == 'next' ? currentYear + 1 : currentYear - 1;

({int year, int month}) shiftMonthlyContext(
    int contextYear, int currentMonth, String direction) {
  if (direction == 'next') {
    if (currentMonth == 12) return (year: contextYear + 1, month: 1);
    return (year: contextYear, month: currentMonth + 1);
  } else {
    if (currentMonth == 1) return (year: contextYear - 1, month: 12);
    return (year: contextYear, month: currentMonth - 1);
  }
}

String shiftWeeklyContext(String weekStartDate, String direction) {
  final parsedDate = parseJalaaliDate(weekStartDate)!;
  final differDays = direction == 'next' ? 7 : -7;
  return _format(addDaysToJalaali(parsedDate, differDays));
}

Map<String, dynamic> updateContextYear(
    Map<String, dynamic> contexts, int newYear) {
  return {
    ...contexts,
    'contextYear': newYear,
    'yearlyContext': {
      ...(contexts['yearlyContext'] as Map),
      'year': newYear,
    },
    'weeklyContext': {
      'weekStartDate': initializeWeeklyContextForMonth(
          newYear, contexts['contextMonth'] as int),
      'startDayOffset': (contexts['weeklyContext'] as Map)['startDayOffset'],
    },
  };
}

Map<String, dynamic> updateContextMonth(
    Map<String, dynamic> contexts, int newMonth) {
  return {
    ...contexts,
    'contextMonth': newMonth,
    'monthlyContext': {
      ...(contexts['monthlyContext'] as Map),
      'month': newMonth,
    },
    'weeklyContext': {
      'weekStartDate': initializeWeeklyContextForMonth(
          contexts['contextYear'] as int, newMonth),
      'startDayOffset': (contexts['weeklyContext'] as Map)['startDayOffset'],
    },
  };
}

String initializeWeeklyContextForMonth(int contextYear, int contextMonth) {
  final firstSaturday =
      getFirstDayOfJalaaliWeek((jy: contextYear, jm: contextMonth, jd: 1));

  if (firstSaturday.jm == contextMonth && firstSaturday.jy == contextYear) {
    return _format(firstSaturday);
  } else {
    return _format(addDaysToJalaali(firstSaturday, 7));
  }
}
