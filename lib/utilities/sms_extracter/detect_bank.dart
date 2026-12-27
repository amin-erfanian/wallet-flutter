// Port of utilities/sms-extracter/detect-bank.js.
import '../../constants/banks.dart';
import '../persian_to_english_digits_utilities.dart';
import '../js_values.dart';
import 'banks/index.dart';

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

String? detectBankBySmsText(String normalizedText) {
  for (final handler in bankHandlers) {
    if (handler.signature?.hasMatch(normalizedText) ?? false) return handler.key;
  }
  return null;
}

/// Returns candidate bank keys, most trusted first:
/// the bank picked by the user, the card number's bank, then the bank named in the SMS.
List<String> detectBankCandidates({Object? bankKey, Object? cardNumber, required String normalizedText}) {
  final candidates = [
    bankKey,
    detectBankByCardNumber(cardNumber),
    detectBankBySmsText(normalizedText),
  ];
  return {
    for (final key in candidates)
      if (jsTruthy(key)) '$key',
  }.toList();
}
