// Port of utilities/sms-extracter/helpers.js. What an extractor gives is a
// plain Map, like the JS object: a draft keeps it as its `metadata`.
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../libs/jalaali.dart' as jalaali;
import '../js_values.dart';
import '../persian_to_english_digits_utilities.dart';

typedef BankSmsExtract = Map<String, dynamic>? Function(String text);

/// banks/*.js: `{ key, signature?, accountPatterns?, extract }`.
class BankSmsHandler {
  const BankSmsHandler({required this.key, required this.extract, this.signature, this.accountPatterns});

  final String key;
  final RegExp? signature;
  final List<RegExp>? accountPatterns;
  final BankSmsExtract extract;
}

/// `new Date()` of the extractor (jest.useFakeTimers in the JS tests).
@visibleForTesting
DateTime Function() smsExtractorNow = DateTime.now;

jalaali.JalaaliDate smsExtractorToday() => jalaali.toJalaali(smsExtractorNow());

const _incomeKeywords = ['واریز', 'دریافت', 'افزایش', 'بستانکار'];
const _expenseKeywords = [
  'برداشت',
  'خرید',
  'پرداخت',
  'پایانه فروش',
  'قسط',
  'انتقال',
  'کسر',
  'بدهکار',
];

final _invisibleMarks = RegExp('[\u200c\u200e\u200f\u202a-\u202e]');
final _lineBreak = RegExp(r'\r?\n');
final _whitespace = RegExp(r'\s+');

/// Unifies digits, Arabic ی/ک, invisible direction marks and whitespace so
/// bank patterns only need to handle a single spelling of each message.
String normalizeSmsText([String rawText = '']) => persianToEnglishDigits(rawText)
    .replaceAll(_invisibleMarks, '')
    .replaceAll('\u064a', '\u06cc')
    .replaceAll('\u0643', '\u06a9')
    .replaceAll('\u066c', ',')
    .split(_lineBreak)
    .map((line) => line.replaceAll(_whitespace, ' ').trim())
    .where((line) => line.isNotEmpty)
    .join('\n');

// حساب:31005  |  حساب :210680218650761  |  حساب9885389910
final accountLinePattern = RegExp(r'^حساب\s*:?\s*(?<account>\d+)$', multiLine: true);

/// Digits only, without leading zeros, so 0142-098 and 142098 compare equal.
String normalizeAccountNumber(Object? value) {
  if (value == null) return '';
  return persianToEnglishDigits('$value').replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+'), '');
}

/// The account number shown in a bank SMS, from patterns with an `account`
/// named group, normalized (see normalizeAccountNumber); null when not shown.
String? extractAccount(String text, [List<RegExp> patterns = const []]) {
  final match = _firstMatch(text, patterns);
  final account = normalizeAccountNumber(match?.namedGroup('account'));
  return account.isEmpty ? null : account;
}

RegExpMatch? _firstMatch(String text, List<RegExp> patterns) {
  for (final pattern in patterns) {
    final match = pattern.firstMatch(text);
    if (match != null) return match;
  }
  return null;
}

/// `match.groups[name]`: null (not an error) when the pattern has no such group.
String? _group(RegExpMatch match, String name) => match.groupNames.contains(name) ? match.namedGroup(name) : null;

// SMS without a year belong to the latest past occurrence of that month/day,
// so an Esfand message read in Farvardin lands in the previous year.
int _inferYear(int month, int day) {
  final (:jy, :jm, :jd) = smsExtractorToday();
  final isInFuture = month > jm || (month == jm && day > jd);
  return isInFuture ? jy - 1 : jy;
}

int _resolveYear(String? rawYear, int month, int day) {
  if (rawYear == null || rawYear.isEmpty) return _inferYear(month, day);
  if (rawYear.length == 4) return int.parse(rawYear);
  return int.parse('14${rawYear.padLeft(2, '0')}');
}

Map<String, dynamic>? _buildDate(RegExpMatch match) {
  final month = int.parse(_group(match, 'month')!);
  final day = int.parse(_group(match, 'day')!);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;

  final parts = {
    'year': '${_resolveYear(_group(match, 'year'), month, day)}',
    'month': '$month'.padLeft(2, '0'),
    'day': '$day'.padLeft(2, '0'),
  };
  return {
    'raw': match[0],
    'value': '${parts['year']}/${parts['month']}/${parts['day']}',
    'parts': parts,
    'source': 'bank-handler',
  };
}

Map<String, dynamic>? _buildTime(RegExpMatch match) {
  final hour = _group(match, 'hour');
  final minute = _group(match, 'minute');
  if (hour == null || minute == null) return null;
  if (int.parse(hour) > 23 || int.parse(minute) > 59) return null;
  return {'raw': match[0], 'value': '${hour.padLeft(2, '0')}:$minute'};
}

String? _resolveType({String? sign, String? label, required String text}) {
  if (sign == '+') return 'income';
  if (sign == '-') return 'expense';
  for (final source in [label, text]) {
    if (source == null || source.isEmpty) continue;
    if (_incomeKeywords.any(source.contains)) return 'income';
    if (_expenseKeywords.any(source.contains)) return 'expense';
  }
  return null;
}

/// Builds a bank specific extractor from regex patterns.
/// - amountPatterns: named groups `amount` (required), `sign`, `label`.
/// - dateTimePatterns: named groups `month`, `day` (required), `year`,
///   `hour`, `minute`. Year may be 2 or 4 digits or missing.
/// Patterns are tried in order and run on normalized text (see normalizeSmsText),
/// so use `ی`/`ک` and English digits. Returns null when the message does not
/// fit, letting the caller fall back to the generic extractor.
BankSmsExtract createBankHandler({
  required List<RegExp> amountPatterns,
  required List<RegExp> dateTimePatterns,
}) {
  return (text) {
    final amountMatch = _firstMatch(text, amountPatterns);
    if (amountMatch == null) return null;

    final rawAmount = _group(amountMatch, 'amount')!;
    final sign = _group(amountMatch, 'sign');
    final value = jsNum(jsNumber(rawAmount.replaceAll(',', '')));
    if (!jsTruthy(value)) return null;

    final dateMatch = _firstMatch(text, dateTimePatterns);
    if (dateMatch == null) return null;

    final date = _buildDate(dateMatch);
    if (date == null) return null;

    return {
      'type': _resolveType(sign: sign, label: _group(amountMatch, 'label'), text: text),
      'date': date,
      'time': _buildTime(dateMatch),
      'amount': {
        'raw': rawAmount,
        'value': value,
        'currency': amountMatch[0]!.contains('تومان') ? 'تومان' : 'ریال',
        'polarity': sign,
      },
    };
  };
}
