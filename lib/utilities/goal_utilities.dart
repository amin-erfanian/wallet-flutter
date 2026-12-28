// Port of utilities/goal.utilities.js. Functions that read "now" take an
// optional `now:` for tests.
import 'get_formatted_date.dart';
import 'jalaali_calculations.dart';
import 'js_values.dart';

const int _dayMs = 24 * 60 * 60 * 1000;

/// How much of the goal is saved, 0-100 (whole percent).
int getGoalProgress({Object? savedAmount, Object? targetAmount}) {
  final targetNumber = jsNumber(targetAmount);
  final target = targetNumber.isNaN ? 0 : targetNumber;
  if (target <= 0) return 0;
  final savedNumber = jsNumber(savedAmount);
  final saved = savedNumber.isNaN ? 0 : savedNumber;
  final progress = saved / target * 100;
  return jsRound(progress).clamp(0, 100).toInt();
}

/// Whole days from today to the goal's date; negative once it has passed.
int getGoalRemainingDays(String date, {String? today, DateTime? now}) {
  final from = today ?? getCurrentJalaaliDateTime(now: now);
  // rounded, since a DST change makes a day 23 or 25 hours long
  return jsRound((jalaaliDateToComparable(date) - jalaaliDateToComparable(from)) / _dayMs).toInt();
}

/// "50 روز مانده", "امروز" or "3 روز گذشته".
String formatGoalRemainingDays(String date, {DateTime? now}) {
  final days = getGoalRemainingDays(date, now: now);
  if (days > 0) return '$days روز مانده';
  if (days == 0) return 'امروز';
  return '${-days} روز گذشته';
}

/// "20 بهمن", with the year when it isn't this year's.
String formatGoalDate(String? date, {DateTime? now}) {
  if (date == null || date.isEmpty) return '';
  final isCurrentYear = jsNumber(date.split('/')[0]) == getJalaaliDate(now ?? DateTime.now()).jy;
  return formatJalaaliFullDate(date, showDayName: false, showYear: !isCurrentYear);
}

/// "50 روز مانده - 20 بهمن".
String formatGoalDeadline(String? date, {DateTime? now}) => (date == null || date.isEmpty)
    ? ''
    : '${formatGoalRemainingDays(date, now: now)} - ${formatGoalDate(date, now: now)}';

// GOAL_ENTRY_TYPES
const String goalEntrySet = 'set';
const String goalEntryUnset = 'unset';

const Map<String, String> goalEntryTitles = {
  'set': 'کنار گذاشتن',
  'unset': 'آزاد کردن',
};

/// The title of a line of the history.
String getGoalEntryTitle(Map<String, dynamic> entry) =>
    entry['isRelease'] == true ? 'آزاد شدن با رسیدن به هدف' : goalEntryTitles['${entry['type']}'] ?? '';

String _pad2(Object v) => '$v'.padLeft(2, '0');

/// "12:00 - 1405/08/08" (the time is local, from createdAt).
String formatEntryTime(Map<String, dynamic> entry) {
  final createdAt = entry['createdAt'];
  final created = createdAt is String && createdAt.isNotEmpty ? DateTime.tryParse(createdAt)?.toLocal() : null;
  final time = created != null ? '${_pad2(created.hour)}:${_pad2(created.minute)}' : '';
  final date = entry['date'];
  final parts = '${jsTruthy(date) ? date : ''}'.split('/');
  final day = parts.length > 2 && parts[2].isNotEmpty ? '${parts[0]}/${_pad2(parts[1])}/${_pad2(parts[2])}' : '';
  return [time, day].where((s) => s.isNotEmpty).join(' - ');
}
