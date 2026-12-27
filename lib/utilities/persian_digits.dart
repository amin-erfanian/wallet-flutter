// `number.toLocaleString('fa-IR', { useGrouping: false })` for whole numbers,
// as the date pickers write it: the same digits in Persian (۰-۹).
import '../libs/jalaali.dart' show toJalaali;
import 'persian_to_english_digits_utilities.dart';

String toPersianDigits(num number) => englishToPersianDigits('$number');

/// `date.toLocaleDateString('fa-IR')`: "۱۴۰۵/۷/۳۰".
String toFaDate(DateTime date) {
  final (:jy, :jm, :jd) = toJalaali(date);
  return englishToPersianDigits('$jy/$jm/$jd');
}

/// `date.toLocaleTimeString('fa-IR', {hour: '2-digit', minute: '2-digit'})`: "۰۹:۰۵".
String toFaTime(DateTime date) =>
    englishToPersianDigits('${'${date.hour}'.padLeft(2, '0')}:${'${date.minute}'.padLeft(2, '0')}');
