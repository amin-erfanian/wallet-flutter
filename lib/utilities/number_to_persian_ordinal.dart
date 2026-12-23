// Port of utilities/number-to-persian-ordinal.js: 1 → اول, 21 → بیست و یکم.
const List<String> _ordinals = [
  'صفرم',
  'اول',
  'دوم',
  'سوم',
  'چهارم',
  'پنجم',
  'ششم',
  'هفتم',
  'هشتم',
  'نهم',
  'دهم',
  'یازدهم',
  'دوازدهم',
  'سیزدهم',
  'چهاردهم',
  'پانزدهم',
  'شانزدهم',
  'هفدهم',
  'هجدهم',
  'نوزدهم',
];

const List<String> _tensOrdinals = ['', '', 'بیست', 'سی‌', 'چهل', 'پنجاه', 'شصت', 'هفتاد', 'هشتاد', 'نود'];

const List<String> _tens = ['', '', 'بیستم', 'سی‌ام', 'چهلم', 'پنجاهم', 'شصتم', 'هفتادم', 'هشتادم', 'نودم'];

/// [n] as the JS function got it: a number or a numeric string.
String numberToPersianOrdinal(Object n) {
  final value = n is num ? n.toInt() : int.parse('$n');
  if (value < 20) return _ordinals[value];
  if (value < 100) {
    if (value % 10 == 0) return _tens[value ~/ 10];
    final ordinal = value % 10 == 1 ? 'یکم' : _ordinals[value % 10];
    return '${_tensOrdinals[value ~/ 10]} و $ordinal';
  }
  final hundredWord = '${_ordinals[value ~/ 100]}صدم';
  final remainder = value % 100;
  if (remainder == 0) return hundredWord;
  return hundredWord.replaceFirst('صدم', 'صد و ') + numberToPersianOrdinal(remainder);
}
