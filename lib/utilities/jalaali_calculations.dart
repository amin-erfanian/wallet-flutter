// Port of utilities/jalaali-calculations.js.
import '../libs/jalaali.dart' as jalaali;
import '../libs/jalaali.dart' show JalaaliDate;

DateTime _toDate(JalaaliDate d) => jalaali.jalaaliToDateTime(d.jy, d.jm, d.jd);

/// Function to subtract days from a Jalaali date.
JalaaliDate subtractDaysFromJalaali(JalaaliDate jalaaliDate, int days) {
  final date = _toDate(jalaaliDate);
  return jalaali.toJalaali(DateTime(date.year, date.month, date.day - days));
}

/// 'امروز' / 'فردا' / 'دیروز' / 'N روز قبل|بعد' relative to now.
/// Same math as JS: ceil((date - now) / day), where `now` includes the time.
String getDateRange(String jalaaliDateString, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final p = jalaali.splitJalaali(jalaaliDateString);
  final gregorianDate = jalaali.jalaaliToDateTime(p[0]!, p[1]!, p[2]!);

  final diffMs = gregorianDate.difference(today).inMicroseconds / 1000;
  var diffInDays = (diffMs / (24 * 60 * 60 * 1000)).ceil();
  if (diffInDays == 0) diffInDays = 0; // JS -0 === 0

  if (diffInDays == 0) return 'امروز';
  if (diffInDays == 1) return 'فردا';
  if (diffInDays == -1) return 'دیروز';

  return '${diffInDays.abs()} روز ${diffInDays < 0 ? 'قبل' : 'بعد'}';
}

/// Function to add days to a Jalaali date.
JalaaliDate addDaysToJalaali(JalaaliDate jalaaliDate, int days) {
  final date = _toDate(jalaaliDate);
  return jalaali.toJalaali(DateTime(date.year, date.month, date.day + days));
}

String? getPreviousMonthJalaali(String? dateString) {
  if (dateString == null || dateString.isEmpty) return null;
  final p = jalaali.splitJalaali(dateString);
  final year = p[0]!, month = p[1]!, day = p[2]!;

  var prevYear = year;
  var prevMonth = month - 1;

  if (prevMonth == 0) {
    prevMonth = 12;
    prevYear -= 1;
  }

  final daysInPrevMonth = jalaali.jalaaliMonthLength(prevYear, prevMonth);
  final prevDay = day < daysInPrevMonth ? day : daysInPrevMonth;

  return '$prevYear/$prevMonth/$prevDay';
}

/// Today's Jalaali date as `jy/jm/jd` (no zero padding).
String getCurrentJalaaliDateTime({DateTime? now}) {
  final jNow = jalaali.toJalaali(now ?? DateTime.now());
  return '${jNow.jy}/${jNow.jm}/${jNow.jd}';
}

/// Saturday = 0 … Friday = 6.
int getJalaaliWeekday(JalaaliDate d) => (jalaali.jsDay(_toDate(d)) + 1) % 7;

JalaaliDate getFirstDayOfJalaaliWeek(JalaaliDate d) {
  final date = _toDate(d);
  final weekday = (jalaali.jsDay(date) + 1) % 7;
  return jalaali.toJalaali(DateTime(date.year, date.month, date.day - weekday));
}

JalaaliDate getLastDayOfJalaaliWeek(JalaaliDate d) {
  final date = _toDate(d);
  // Weekday in Jalaali perspective: Saturday = 0, Friday = 6
  final weekday = (jalaali.jsDay(date) + 1) % 7;
  // Move forward to the Friday of the same week
  return jalaali
      .toJalaali(DateTime(date.year, date.month, date.day + (6 - weekday)));
}

int getJalaaliYearLength(int jy) => jalaali.isLeapJalaaliYear(jy) ? 366 : 365;

/// `action == 'next'` → next day, anything else → previous day.
String getDay(String jalaaliDateString, String? action) {
  final p = jalaali.splitJalaali(jalaaliDateString);
  final g = jalaali.toGregorian(p[0]!, p[1]!, p[2]!);
  final gregorianDate = action == 'next'
      ? DateTime(g.gy, g.gm, g.gd + 1)
      : DateTime(g.gy, g.gm, g.gd - 1);
  final j = jalaali.toJalaali(gregorianDate);
  return '${j.jy}/${j.jm}/${j.jd}';
}
