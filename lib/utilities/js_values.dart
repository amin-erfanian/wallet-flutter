// Helpers that keep JS value semantics where Dart differs (see js_array.dart
// for arrays).

/// JS truthiness: null, false, 0, NaN and '' are falsy.
bool jsTruthy(Object? value) {
  if (value == null || value == false) return false;
  if (value is num) return value != 0 && !value.isNaN;
  if (value is String) return value.isNotEmpty;
  return true;
}

/// JS `Number(value)`: null → 0, booleans → 0/1, '' or blanks → 0, numeric
/// strings (trimmed) → their value, anything else → NaN.
double jsNumber(Object? value) {
  if (value == null) return 0;
  if (value is num) return value.toDouble();
  if (value is bool) return value ? 1 : 0;
  if (value is String) {
    final text = value.trim();
    if (text.isEmpty) return 0;
    if (text == 'Infinity' || text == '+Infinity') return double.infinity;
    if (text == '-Infinity') return double.negativeInfinity;
    // Dart's parser accepts forms JS doesn't ("1e", "NaN" is handled below)
    if (text == 'NaN') return double.nan;
    return double.tryParse(text) ?? double.nan;
  }
  return double.nan;
}

/// JS `Math.round`: halves round up (towards +∞), unlike Dart's `round()`.
double jsRound(num value) {
  if (value.isNaN || value.isInfinite) return value.toDouble();
  return (value + 0.5).floorToDouble();
}

/// A whole double back to an int (so `100.0` prints and compares like JS 100).
num jsNum(num value) =>
    value is double && value.isFinite && value == value.truncateToDouble() && value.abs() < 9e15
        ? value.toInt()
        : value;

/// JS `new Date().toISOString()`: UTC with exactly 3 fraction digits
/// (`2026-12-16T08:30:00.123Z`). Dart's toIso8601String adds microseconds,
/// which would sort differently from JS-made createdAt strings.
String jsIsoString([DateTime? date]) {
  final d = (date ?? DateTime.now()).toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  final year = d.year >= 0 && d.year <= 9999 ? d.year.toString().padLeft(4, '0') : d.year.toString();
  return '$year-${two(d.month)}-${two(d.day)}T${two(d.hour)}:${two(d.minute)}:${two(d.second)}.'
      '${d.millisecond.toString().padLeft(3, '0')}Z';
}
