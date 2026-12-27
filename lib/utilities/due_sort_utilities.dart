// The comparers the note and check stores' getters share (stores/note/
// getters.js, stores/check/getters.js): by due date, and by creation, which
// a record's ObjectId holds.
import 'get_formatted_date.dart';
import 'js_values.dart';
import 'rec.dart';

typedef RecCompare = int Function(Rec a, Rec b);

/// Compares like a JS comparer returning `a - b`: NaN counts as equal.
int compareNumbers(num a, num b) {
  final d = a - b;
  return d.isNaN || d == 0 ? 0 : (d > 0 ? 1 : -1);
}

num _due(Rec record) {
  try {
    return jalaaliDateToComparable('${record['due']}');
  } catch (_) {
    return double.nan;
  }
}

int byDueAsc(Rec a, Rec b) => compareNumbers(_due(a), _due(b));

/// The time in a record's ObjectId, 0 when it isn't one.
int createdAtOf(Rec record) {
  final id = '${record['id'] ?? ''}';
  if (!RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(id)) return 0;
  return int.parse(id.substring(0, 8), radix: 16) * 1000;
}

int byCreationDesc(Rec a, Rec b) => compareNumbers(createdAtOf(b), createdAtOf(a));

int byIndexAsc(Rec a, Rec b) => compareNumbers(jsNumber(a['index'] ?? 0), jsNumber(b['index'] ?? 0));

/// The first comparer that tells them apart (`first || second`).
RecCompare compareBy(List<RecCompare> comparers) => (a, b) {
      for (final compare in comparers) {
        final d = compare(a, b);
        if (d != 0) return d;
      }
      return 0;
    };

/// The records not deleted, sorted stably like JS sort.
List<Rec> sortAlive(List<Rec> records, RecCompare compare) {
  final indexed = [
    for (final (i, r) in records.indexed)
      if (r['isDeleted'] != true) (i, r),
  ]..sort((a, b) {
      final d = compare(a.$2, b.$2);
      return d != 0 ? d : a.$1 - b.$1;
    });
  return [for (final e in indexed) e.$2];
}

/// After every record's index: the place at the end of the manual order.
int nextIndexOf(List<Rec> records) {
  num max = -1;
  for (final record in records) {
    final index = jsNumber(record['index'] ?? 0);
    if (index > max) max = index;
  }
  return max.toInt() + 1;
}
