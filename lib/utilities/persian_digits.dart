// `number.toLocaleString('fa-IR', { useGrouping: false })` for whole numbers,
// as the date pickers write it: the same digits in Persian (۰-۹).
import 'persian_to_english_digits_utilities.dart';

String toPersianDigits(num number) => englishToPersianDigits('$number');
