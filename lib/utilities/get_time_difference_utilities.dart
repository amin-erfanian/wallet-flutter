// Port of utilities/get-time-difference.utilities.js, plus [parseStoredDate]
// for the dates the app keeps in localStorage.

/// The JS `new Date(value)` of a stored date: a timestamp (number or numeric
/// string), a Dart `DateTime.toString()`/ISO string, or the `Date.toString()`
/// the Vue app stored for `lastSyncDate` (e.g.
/// "Wed Dec 16 2026 10:05:00 GMT+0330 (Iran Standard Time)").
DateTime? parseStoredDate(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is num) return DateTime.fromMillisecondsSinceEpoch(value.toInt());
  final text = '$value'.trim();
  if (text.isEmpty) return null;
  final asNumber = num.tryParse(text);
  if (asNumber != null) {
    return DateTime.fromMillisecondsSinceEpoch(asNumber.toInt());
  }
  final parsed = DateTime.tryParse(text);
  if (parsed != null) return parsed;

  final js = RegExp(
    r'^\w{3} (\w{3}) (\d{1,2}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT([+-])(\d{2})(\d{2})',
  ).firstMatch(text);
  if (js == null) return null;
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final month = months.indexOf(js[1]!) + 1;
  if (month == 0) return null;
  final sign = js[7] == '-' ? -1 : 1;
  final offset = Duration(hours: int.parse(js[8]!), minutes: int.parse(js[9]!)) * sign;
  return DateTime.utc(
    int.parse(js[3]!),
    month,
    int.parse(js[2]!),
    int.parse(js[4]!),
    int.parse(js[5]!),
    int.parse(js[6]!),
  ).subtract(offset).toLocal();
}

/// e.g. "۲ روز و ۳ ساعت قبل" (with Latin digits, like the JS template
/// literals). '-' when [oldDate] is missing.
String getTimeDifference(Object? oldDate, Object? newDate) {
  if (oldDate == null || oldDate == '' || oldDate == 0) return '-';
  final from = parseStoredDate(oldDate);
  final to = parseStoredDate(newDate);
  // JS: an invalid date gives NaN, and every comparison below is false
  if (from == null || to == null) return 'کمتر از یک دقیقه قبل';

  final diffMs = to.millisecondsSinceEpoch - from.millisecondsSinceEpoch;
  final diffMinutes = (diffMs / (1000 * 60)).floor();
  final diffHours = (diffMinutes / 60).floor();
  final diffDays = (diffHours / 24).floor();
  final diffMonths = (diffDays / 30).floor();

  if (diffMonths >= 1) return '$diffMonths ماه قبل';
  if (diffDays >= 1) {
    final remainingHours = diffHours % 24;
    return remainingHours > 0
        ? '$diffDays روز و $remainingHours ساعت قبل'
        : '$diffDays روز قبل';
  }
  if (diffHours >= 1) {
    final remainingMinutes = diffMinutes % 60;
    return remainingMinutes > 0
        ? '$diffHours ساعت و $remainingMinutes دقیقه قبل'
        : '$diffHours ساعت قبل';
  }
  if (diffMinutes >= 1) return '$diffMinutes دقیقه قبل';
  return 'کمتر از یک دقیقه قبل';
}
