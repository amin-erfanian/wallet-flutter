// Port of utilities/compare-jalaali-date.utilities.js.
import '../libs/jalaali.dart' show splitJalaali;

int compareJalaaliDates(String dateA, String dateB) {
  final a = splitJalaali(dateA);
  final b = splitJalaali(dateB);

  if (a[0] != b[0]) return (a[0] ?? 0) - (b[0] ?? 0);
  if (a[1] != b[1]) return (a[1] ?? 0) - (b[1] ?? 0);
  return (a[2] ?? 0) - (b[2] ?? 0);
}
