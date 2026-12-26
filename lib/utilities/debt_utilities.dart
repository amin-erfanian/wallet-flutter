// Port of utilities/debt.utilities.js.
import 'get_formatted_date.dart';
import 'js_values.dart';

/// A debt's `due` is the day it happened; settlement due dates are the
/// contact's. Older app versions asked for a due date there instead: a `due`
/// after the day the debt was written down is one of those, and is still
/// shown as a due date.
bool hasLegacyDueDate(Map<String, dynamic>? debt) {
  final createdRaw = debt?['createdAt'];
  num createdAt = jsNumber(createdRaw);
  if (createdAt.isNaN || createdAt == 0) {
    final parsed = createdRaw is String ? DateTime.tryParse(createdRaw) : null;
    createdAt = parsed?.millisecondsSinceEpoch ?? 0;
  }
  if (!jsTruthy(debt?['due']) || createdAt == 0) return false;

  final created = DateTime.fromMillisecondsSinceEpoch(createdAt.toInt());
  final createdDay = DateTime(created.year, created.month, created.day).millisecondsSinceEpoch;
  return jalaaliDateToComparable('${debt!['due']}') > createdDay;
}
