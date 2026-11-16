// Port of the `jalaali-js` npm package (v1.x) used across the Vue app.
// The algorithms are copied 1:1 (not delegated to shamsi_date) because
// jalaali-js does not validate its input: toGregorian(1403, 12, 30) in a
// non-leap year silently rolls over to the next day, and the app relies on it.
//
// JS `new Date(gy, gm - 1, gd)` → Dart `DateTime(gy, gm, gd)` (local time).
// JS `date.getDay()` (0 = Sunday) → [jsDay].

typedef JalaaliDate = ({int jy, int jm, int jd});
typedef GregorianDate = ({int gy, int gm, int gd});

const List<int> _breaks = [
  -61, 9, 38, 199, 426, 686, 756, 818, 1111, 1181, 1210, //
  1635, 2060, 2097, 2192, 2262, 2324, 2394, 2456, 3178,
];

/// JS `~~(a / b)`: integer division truncating toward zero.
int _div(int a, int b) => a ~/ b;

/// JS `a - ~~(a / b) * b` (sign follows the dividend).
int _mod(int a, int b) => a - (a ~/ b) * b;

/// `jalaali.toJalaali(date)` for a Dart [DateTime] (uses its local Y/M/D).
JalaaliDate toJalaali(DateTime date) =>
    toJalaaliYmd(date.year, date.month, date.day);

/// `jalaali.toJalaali(gy, gm, gd)`.
JalaaliDate toJalaaliYmd(int gy, int gm, int gd) => _d2j(_g2d(gy, gm, gd));

/// `jalaali.toGregorian(jy, jm, jd)`.
GregorianDate toGregorian(int jy, int jm, int jd) => _d2g(_j2d(jy, jm, jd));

/// `new Date(gy, gm - 1, gd)` for a Jalaali date (local midnight).
DateTime jalaaliToDateTime(int jy, int jm, int jd) {
  final g = toGregorian(jy, jm, jd);
  return DateTime(g.gy, g.gm, g.gd);
}

/// JS `Date.prototype.getDay()`: 0 = Sunday … 6 = Saturday.
int jsDay(DateTime date) => date.weekday % 7;

bool isValidJalaaliDate(int jy, int jm, int jd) =>
    jy >= -61 &&
    jy <= 3177 &&
    jm >= 1 &&
    jm <= 12 &&
    jd >= 1 &&
    jd <= jalaaliMonthLength(jy, jm);

bool isLeapJalaaliYear(int jy) => _jalCalLeap(jy) == 0;

int jalaaliMonthLength(int jy, int jm) {
  if (jm <= 6) return 31;
  if (jm <= 11) return 30;
  if (isLeapJalaaliYear(jy)) return 30;
  return 29;
}

int _jalCalLeap(int jy) {
  final bl = _breaks.length;
  var jp = _breaks[0];
  var jump = 0;
  if (jy < jp || jy >= _breaks[bl - 1]) {
    throw ArgumentError('Invalid Jalaali year $jy');
  }
  for (var i = 1; i < bl; i += 1) {
    final jm = _breaks[i];
    jump = jm - jp;
    if (jy < jm) break;
    jp = jm;
  }
  var n = jy - jp;
  if (jump - n < 6) n = n - jump + _div(jump + 4, 33) * 33;
  var leap = _mod(_mod(n + 1, 33) - 1, 4);
  if (leap == -1) leap = 4;
  return leap;
}

({int leap, int gy, int march}) _jalCal(int jy, bool withoutLeap) {
  final bl = _breaks.length;
  final gy = jy + 621;
  var leapJ = -14;
  var jp = _breaks[0];
  var jump = 0;
  if (jy < jp || jy >= _breaks[bl - 1]) {
    throw ArgumentError('Invalid Jalaali year $jy');
  }
  for (var i = 1; i < bl; i += 1) {
    final jm = _breaks[i];
    jump = jm - jp;
    if (jy < jm) break;
    leapJ = leapJ + _div(jump, 33) * 8 + _div(_mod(jump, 33), 4);
    jp = jm;
  }
  var n = jy - jp;
  leapJ = leapJ + _div(n, 33) * 8 + _div(_mod(n, 33) + 3, 4);
  if (_mod(jump, 33) == 4 && jump - n == 4) leapJ += 1;
  final leapG = _div(gy, 4) - _div((_div(gy, 100) + 1) * 3, 4) - 150;
  final march = 20 + leapJ - leapG;
  if (withoutLeap) return (leap: 0, gy: gy, march: march);
  if (jump - n < 6) n = n - jump + _div(jump + 4, 33) * 33;
  var leap = _mod(_mod(n + 1, 33) - 1, 4);
  if (leap == -1) leap = 4;
  return (leap: leap, gy: gy, march: march);
}

int _j2d(int jy, int jm, int jd) {
  final r = _jalCal(jy, true);
  return _g2d(r.gy, 3, r.march) + (jm - 1) * 31 - _div(jm, 7) * (jm - 7) + jd - 1;
}

JalaaliDate _d2j(int jdn) {
  final gy = _d2g(jdn).gy;
  var jy = gy - 621;
  final r = _jalCal(jy, false);
  final jdn1f = _g2d(gy, 3, r.march);
  var k = jdn - jdn1f;
  if (k >= 0) {
    if (k <= 185) {
      return (jy: jy, jm: 1 + _div(k, 31), jd: _mod(k, 31) + 1);
    } else {
      k -= 186;
    }
  } else {
    jy -= 1;
    k += 179;
    if (r.leap == 1) k += 1;
  }
  return (jy: jy, jm: 7 + _div(k, 30), jd: _mod(k, 30) + 1);
}

int _g2d(int gy, int gm, int gd) {
  var d = _div((gy + _div(gm - 8, 6) + 100100) * 1461, 4) +
      _div(153 * _mod(gm + 9, 12) + 2, 5) +
      gd -
      34840408;
  d = d - _div(_div(gy + 100100 + _div(gm - 8, 6), 100) * 3, 4) + 752;
  return d;
}

GregorianDate _d2g(int jdn) {
  var j = 4 * jdn + 139361631;
  j = j + _div(_div(4 * jdn + 183187720, 146097) * 3, 4) * 4 - 3908;
  final i = _div(_mod(j, 1461), 4) * 5 + 308;
  final gd = _div(_mod(i, 153), 5) + 1;
  final gm = _mod(_div(i, 153), 12) + 1;
  final gy = _div(j, 1461) - 100100 + _div(8 - gm, 6);
  return (gy: gy, gm: gm, gd: gd);
}

/// JS `'1403/01/05'.split('/').map(Number)` for the integer cases the app
/// produces: '' → 0, non-numeric → null (NaN).
int? jsNumber(String s) {
  final t = s.trim();
  if (t.isEmpty) return 0;
  return int.tryParse(t) ?? double.tryParse(t)?.truncate();
}

/// Splits a `y/m/d` string into numbers (missing parts → null, like
/// destructuring an array that is too short).
List<int?> splitJalaali(String? s) {
  final parts = (s ?? '').split('/').map(jsNumber).toList();
  while (parts.length < 3) {
    parts.add(null);
  }
  return parts;
}
