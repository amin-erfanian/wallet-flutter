// Port of utilities/getFormattedDate.js.
import '../libs/jalaali.dart' as jalaali;
import '../libs/jalaali.dart' show JalaaliDate;

/// `{ dateEn: Date, dateFa: 'jy/jm/jd' }` from the JS code.
typedef DateObject = ({DateTime dateEn, String dateFa});

const List<int> _jalaaliDays = [6, 0, 1, 2, 3, 4, 5];

const List<String> persianDays = [
  'شنبه',
  'یکشنبه',
  'دوشنبه',
  'سه‌شنبه',
  'چهارشنبه',
  'پنج‌شنبه',
  'جمعه',
];

const List<String> persianMonths = [
  'فروردین',
  'اردیبهشت',
  'خرداد',
  'تیر',
  'مرداد',
  'شهریور',
  'مهر',
  'آبان',
  'آذر',
  'دی',
  'بهمن',
  'اسفند',
];

String getFormattedDate(DateObject? date, {DateTime? now}) {
  if (date == null) return '';

  final jToday = jalaali.toJalaali(now ?? DateTime.now());
  final weekDay =
      persianDays[_jalaaliDays.indexOf(jalaali.jsDay(date.dateEn))];

  if ('${jToday.jy}/${jToday.jm}/${jToday.jd}' == date.dateFa) return 'امروز';
  return '$weekDay، ${date.dateFa}';
}

JalaaliDate getJalaaliDate(DateTime date) => jalaali.toJalaali(date);

String getJalaaliStringDate(DateTime? date) {
  if (date == null) return '';
  final j = getJalaaliDate(date);
  return '${j.jy}/${j.jm}/${j.jd}';
}

String getDayNameAndDateFromGregorian(String jalaaliStringDate,
    {DateTime? now}) {
  return getFormattedDate(getDateObject(jalaaliStringDate), now: now);
}

String formatJalaaliFullDate(
  String? jalaaliStringDate, {
  bool showDayName = true,
  bool showYear = true,
}) {
  if (jalaaliStringDate == null || jalaaliStringDate.isEmpty) return '';
  final p = jalaali.splitJalaali(jalaaliStringDate);
  if (p.any((v) => v == null)) return jalaaliStringDate;
  final jy = p[0]!, jm = p[1]!, jd = p[2]!;

  final gregorianDate = jalaali.jalaaliToDateTime(jy, jm, jd);

  final idx = _jalaaliDays.indexOf(jalaali.jsDay(gregorianDate));
  final weekDay = idx >= 0 ? persianDays[idx] : persianDays[0];
  final monthName =
      (jm >= 1 && jm <= 12) ? persianMonths[jm - 1] : jm.toString();
  final dayNumber = jd.toString();

  final parts = <String>[];
  if (showDayName) parts.add(weekDay);
  parts
    ..add(dayNumber)
    ..add(monthName);
  if (showYear) parts.add('$jy');

  return parts.join(' ');
}

const Map<int, String> _relativeDayNames = {-1: 'دیروز', 0: 'امروز', 1: 'فردا'};

/// دیروز / امروز / فردا, or the weekday for any other date.
String getRelativeDayName(String jalaaliStringDate, {DateTime? now}) {
  final today = getJalaaliDate(now ?? DateTime.now());
  // rounded, since a DST change makes a day 23 or 25 hours long
  final diffInDays = ((jalaaliDateToComparable(jalaaliStringDate) -
              jalaaliDateToComparable('${today.jy}/${today.jm}/${today.jd}')) /
          (24 * 60 * 60 * 1000))
      .round();
  return _relativeDayNames[diffInDays] ??
      formatJalaaliFullDate(jalaaliStringDate).split(' ')[0];
}

/// A Jalaali date with today/yesterday/tomorrow in place of the day name, and
/// the year only when it's not the current one: "امروز 23 آبان",
/// "سه‌شنبه 14 مهر 1407".
String formatRelativeJalaaliDate(String? jalaaliStringDate, {DateTime? now}) {
  if (jalaaliStringDate == null || jalaaliStringDate.isEmpty) return '';
  final isCurrentYear = jalaali.jsNumber(jalaaliStringDate.split('/')[0]) ==
      getJalaaliDate(now ?? DateTime.now()).jy;

  final fullDate =
      formatJalaaliFullDate(jalaaliStringDate, showYear: !isCurrentYear);

  // swap the day name (the first word) for the relative one
  return [
    getRelativeDayName(jalaaliStringDate, now: now),
    ...fullDate.split(' ').skip(1),
  ].join(' ');
}

/// The day name and the zero-padded date: "امروز 1405/08/08".
String formatRelativeNumericDate(String? jalaaliStringDate, {DateTime? now}) {
  if (jalaaliStringDate == null || jalaaliStringDate.isEmpty) return '';
  final parts = jalaaliStringDate.split('/');
  final padded =
      '${parts[0]}/${parts[1].padLeft(2, '0')}/${parts[2].padLeft(2, '0')}';
  return '${getRelativeDayName(jalaaliStringDate, now: now)} $padded';
}

/// A Jalaali date as a sortable number (1403/5/7 -> 14030507), without the
/// Gregorian conversion of jalaaliDateToComparable. Unpadded dates work too.
int jalaaliDateKey(Object? date) {
  final text = date?.toString() ?? '';
  final firstSlash = text.indexOf('/');
  final secondSlash = firstSlash < 0 ? -1 : text.indexOf('/', firstSlash + 1);
  if (firstSlash < 0 || secondSlash < 0) return 0;
  // JS Number(): '' → 0, junk → NaN (null here)
  num? n(String s) => s.trim().isEmpty ? 0 : num.tryParse(s.trim());
  final y = n(text.substring(0, firstSlash));
  final m = n(text.substring(firstSlash + 1, secondSlash));
  final d = n(text.substring(secondSlash + 1));
  // JS: NaN || 0
  if (y == null || m == null || d == null) return 0;
  return (y * 10000 + m * 100 + d).toInt();
}

DateObject getDateObject(String jalaaliStringDate) {
  final p = jalaali.splitJalaali(jalaaliStringDate);
  final gregorianDate = jalaali.jalaaliToDateTime(p[0]!, p[1]!, p[2]!);
  return (dateEn: gregorianDate, dateFa: getJalaaliStringDate(gregorianDate));
}

/// Milliseconds since epoch of the Jalaali date's local midnight.
int jalaaliDateToComparable(String dateStr) {
  final p = jalaali.splitJalaali(dateStr);
  return jalaali.jalaaliToDateTime(p[0]!, p[1]!, p[2]!).millisecondsSinceEpoch;
}
