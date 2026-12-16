// Port of utilities/sms-extracter/detect-bank.js: detectBankByCardNumber.
// detectBankBySmsText / detectBankCandidates come with the SMS reader
// (Phase 13, they need the bank SMS handlers).
import '../../constants/banks.dart';
import '../persian_to_english_digits_utilities.dart';

// Longest prefix wins, so e.g. Blu (6219861) is not mistaken for Saman (621986).
final List<({String prefix, String key})> _cardPrefixes = () {
  final prefixes = [
    for (final bank in BANKS)
      for (final prefix in (bank['cardPrefixes'] as List? ?? const []))
        (prefix: '$prefix', key: '${bank['key']}'),
  ];
  // stable, like the JS sort
  final indexed = prefixes.asMap().entries.toList()
    ..sort((a, b) {
      final byLength = b.value.prefix.length - a.value.prefix.length;
      return byLength != 0 ? byLength : a.key - b.key;
    });
  return [for (final e in indexed) e.value];
}();

String? detectBankByCardNumber(Object? cardNumber) {
  if (cardNumber == null || cardNumber == '' || cardNumber == 0 || cardNumber == false) return null;
  final digits = persianToEnglishDigits('$cardNumber').replaceAll(RegExp(r'\D'), '');
  for (final entry in _cardPrefixes) {
    if (digits.startsWith(entry.prefix)) return entry.key;
  }
  return null;
}
