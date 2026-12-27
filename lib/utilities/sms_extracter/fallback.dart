// Port of utilities/sms-extracter/fallback.js: the generic extractor, for
// banks without a handler and messages a handler doesn't recognize.
import '../js_values.dart';
import '../persian_to_english_digits_utilities.dart';
import 'helpers.dart' show smsExtractorToday;

const List<String> _pendingConfirmationKeywords = [
  'رمز زیر را وارد نمایید',
  'رمز زير را وارد نمايید',
  'رمز زیر را وارد نماييد',
  'درصورت تایید',
  'در صورت تایید',
  'درصورت تاييد',
  'در صورت تاييد',
  'جهت تایید',
  'جهت تاييد',
  'یكباررمز',
  'یکباررمز',
  'عدد محرمانه',
  'درخواست پرداخت پذیرنده',
  'درخواست پرداخت پذيرنده',
  'سامانه پل',
];

final List<RegExp> _pendingConfirmationPatterns = [
  RegExp(r'رمز\s+زیر\s+را\s+وارد\s+نم[اآ]یید', unicode: true),
  RegExp(r'رمز\s+زير\s+را\s+وارد\s+نم[اآ]يید', unicode: true),
  RegExp(r'عدد\s+محرمانه[\s:]*\d{4,8}', unicode: true),
  RegExp(r'یک?باررمز\s+شما\s+جهت', unicode: true),
  RegExp(r'رمز[\s\S]{0,30}جهت\s+تایید', unicode: true),
  RegExp(r'رمز[\s\S]{0,30}جهت\s+تاييد', unicode: true),
];

const List<String> _expenseKeywords = [
  'برداشت',
  'پرداخت',
  'خرید',
  'خريد',
  'پرید',
  'هزینه',
  'انتقال',
  'کارت به کارت',
  'کسر',
  'بدهکار',
  'خرج',
];

const List<String> _balanceKeywords = [
  'مانده',
  'ماندە',
  'موجودی',
  'موجودي',
  'باقیمانده',
  'باقيمانده',
  'اعتبار',
];

const List<String> _incomeKeywords = [
  'واریز',
  'واريز',
  'نشست',
  'دریافت',
  'دريافت',
  'افزایش',
  'افزايش',
  'وصول',
  'واریزی',
  'واريزي',
  'واریزی',
  'شارژ شد',
  'بستانکار',
  'افزوده شد',
];

const List<String> _otpKeywords = [
  'رمز پویا',
  'رمزپویا',
  'کد تایید',
  'کدتایید',
  'کد یکبار مصرف',
  'کدیکبارمصرف',
  'رمز یکبار مصرف',
  'رمزیکبارمصرف',
  'کد فعالسازی',
  'کدفعالسازی',
  'کد امنیتی',
  'کدامنیتی',
  'otp',
];

final List<RegExp> _otpPatterns = [
  RegExp(r'کد\s*(?:شما|تایید|یکبار\s*مصرف|امنیتی|فعالسازی)[\s:]*\d{4,8}', caseSensitive: false),
  RegExp(r'رمز\s*(?:پویا|یکبار\s*مصرف|شما)[\s:]*\d{4,8}', caseSensitive: false),
  RegExp(r'(?:otp|رمز|کد)[\s:]*\d{4,8}', caseSensitive: false),
  RegExp(r'\d{4,8}\s*(?:کد|رمز|otp)', caseSensitive: false),
];

const Map<String, String> _monthNameMap = {
  'فروردین': '01',
  'فروردين': '01',
  'اردیبهشت': '02',
  'ارديبهشت': '02',
  'خرداد': '03',
  'تیر': '04',
  'تير': '04',
  'مرداد': '05',
  'شهریور': '06',
  'شهريور': '06',
  'مهر': '07',
  'آبان': '08',
  'آذر': '09',
  'اذر': '09',
  'دی': '10',
  'دي': '10',
  'بهمن': '11',
  'اسفند': '12',
};

final String _monthNamePattern = _monthNameMap.keys.join('|');

final List<RegExp> _numericDateRegexes = [
  RegExp(r'((?:13|14)\d{2})[./-]([12]\d|3[01]|0?[1-9]|1[0-2])[./-]([12]\d|3[01]|0?[1-9])'),
  RegExp(r'(\d{2})[./-]([12]\d|3[01]|0?[1-9]|1[0-2])[./-]([12]\d|3[01]|0?[1-9])'),
];

final RegExp _timeRegex = RegExp(r'\b([01]?\d|2[0-3])[_:-]([0-5]\d)\b');
final RegExp _amountRegex = RegExp(r'([+-]?\d[\d,٬]*(?:\.\d+)?)(?:\s|\u200c)*(ریال|ريال|تومان|تومن|تومان)');
final RegExp _signedAmountRegex = RegExp(r'([+-])(\d[\d,٬]*(?:\.\d+)?)');
final RegExp _trailingSignedAmountRegex = RegExp(r'(\d[\d,٬]*(?:\.\d+)?)([+-])');
final RegExp _partialDateRegex = RegExp(r'(?:^|\s)(\d{1,2})[./_-](\d{1,2})(?=[_\s:-]|$|\b)');
final RegExp _compactDateRegex = RegExp(r'\b(\d{2})(\d{2})[_:-]([01]?\d|2[0-3])[_:-]([0-5]\d)\b');
final RegExp _yymmddTimeRegex = RegExp(r'\b(\d{2})(\d{2})(\d{2})[_:-]([01]?\d|2[0-3])[_:-]([0-5]\d)\b');

final RegExp _dateTimeCombinedRegex = RegExp(r'((?:13|14)?\d{2,4})[./-](0?[1-9]|1[0-2])[./-](0?[1-9]|[12]\d|3[01])[\s_-]([01]?\d|2[0-3])[_:-]([0-5]\d)');


final RegExp _dateWithMonthRegex = RegExp(
  '((?:13|14)\\d{2}|\\d{2})[\\s./-]+($_monthNamePattern)[\\s./-]+((?:0?[1-9])|[12]\\d|3[01])',
  unicode: true,
);

final RegExp _dateWithMonthReversedRegex = RegExp(
  '((?:0?[1-9])|[12]\\d|3[01])[\\s./-]+($_monthNamePattern)[\\s./-]+((?:13|14)\\d{2}|\\d{2})',
  unicode: true,
);

final RegExp _whitespace = RegExp(r'\s+');
final RegExp _digit = RegExp(r'\d');
final RegExp _nonDigit = RegExp(r'\D');
final RegExp _separators = RegExp('[,\u066c]');

Map<String, dynamic> buildEmptyResult() => {'type': null, 'date': null, 'time': null, 'amount': null};

bool isOtpOrPasswordMessage(Object? text) {
  if (text is! String || text.isEmpty) return false;

  final normalized = text.replaceAll(_whitespace, ' ').toLowerCase();
  final normalizedFarsi = persianToEnglishDigits(normalized);

  if (_otpKeywords.any((kw) => normalized.contains(kw.toLowerCase()))) return true;

  if (_pendingConfirmationKeywords.any((kw) => normalized.contains(kw.toLowerCase()))) return true;

  if (_otpPatterns.any((p) => p.hasMatch(normalizedFarsi))) return true;

  if (_pendingConfirmationPatterns.any((p) => p.hasMatch(normalized))) return true;

  final shortCodePattern = RegExp(r'^\s*(?:کد|رمز|otp)[\s:]*(\d{4,8})\s*$', caseSensitive: false);
  if (shortCodePattern.hasMatch(normalizedFarsi)) return true;

  final hasShortCode = RegExp(r'\b\d{4,8}\b').hasMatch(normalizedFarsi);
  final hasTransactionKeyword =
      [..._expenseKeywords, ..._incomeKeywords].any((kw) => normalized.contains(kw.toLowerCase()));
  final hasAmount = _amountRegex.hasMatch(normalizedFarsi) || _signedAmountRegex.hasMatch(normalizedFarsi);

  if (hasShortCode && !hasTransactionKeyword && !hasAmount && normalized.length < 50) {
    final numericRatio = _digit.allMatches(normalizedFarsi).length / normalizedFarsi.length;
    if (numericRatio > 0.3) return true;
  }

  return false;
}

bool _isValidTransaction(Map<String, dynamic> extractedData) {
  if (extractedData['amount'] == null) return false;
  return extractedData['type'] != null || extractedData['date'] != null;
}

/// The default export: the generic extractor.
Map<String, dynamic> extractWithFallback(Object? rawText) {
  if (rawText is! String) return buildEmptyResult();

  final trimmed = rawText.trim();
  if (trimmed.isEmpty) return buildEmptyResult();

  if (isOtpOrPasswordMessage(trimmed)) return buildEmptyResult();

  final normalizedWhitespace = trimmed.replaceAll('_', ' ').replaceAll(_whitespace, ' ');
  final textWithEnglishDigits = persianToEnglishDigits(normalizedWhitespace);

  final amount = _extractAmount(textWithEnglishDigits);
  final extractedData = {
    'type': _detectTransactionType(normalizedWhitespace, amount),
    'date': _extractDate(textWithEnglishDigits),
    'time': _extractTime(textWithEnglishDigits),
    'amount': amount,
  };

  if (!_isValidTransaction(extractedData)) return buildEmptyResult();

  return extractedData;
}

String? _detectTransactionType(String text, Map<String, dynamic>? amount) {
  final sanitized = text.replaceAll(_whitespace, ' ');

  if (amount?['polarity'] == '+') return 'income';
  if (amount?['polarity'] == '-') return 'expense';

  if (_incomeKeywords.any(sanitized.contains)) return 'income';
  if (_expenseKeywords.any(sanitized.contains)) return 'expense';

  return null;
}

final RegExp _monthDayTimeRegex =
    RegExp(r'\b(0?[1-9]|1[0-2])[./-](0?[1-9]|[12]\d|3[01])[_-]([01]?\d|2[0-3])[_:-]([0-5]\d)\b');

final RegExp _timeAfterDateRegex = RegExp(
    r'(?:(?:13|14)?\d{1,4}[./-])?(?:0?[1-9]|1[0-2])[./-](?:0?[1-9]|[12]\d|3[01])[_-]([01]?\d|2[0-3])[_:-]([0-5]\d)');

Map<String, dynamic>? _extractDate(String text) {
  final combined = _extractCombinedDateTime(text);
  if (combined != null) return combined.date;

  final yymmddDate = _extractYYMMDDDate(text);
  if (yymmddDate != null) return yymmddDate;

  final mdTimeMatch = _monthDayTimeRegex.firstMatch(text);
  if (mdTimeMatch != null) {
    final month = mdTimeMatch[1]!;
    final day = mdTimeMatch[2]!;
    return _buildDatePayload('$month/$day', _getCurrentJalaaliYear(), month, day, 'partial-with-time');
  }

  bool isMonthAndDay(Map<String, dynamic> payload) {
    final parts = payload['parts'] as Map;
    return int.parse('${parts['month']}') <= 12 && int.parse('${parts['day']}') <= 31;
  }

  for (final regex in _numericDateRegexes) {
    final payload = _matchDateByRegex(text, regex, source: 'numeric');
    if (payload != null) {
      // normalizeYear always gives four digits, so (like in the JS) the
      // day-month-year reading below is only a safeguard
      if ('${(payload['parts'] as Map)['year']}'.length == 4) return payload;
      if (isMonthAndDay(payload)) return payload;
      final dmyPayload = _matchDateByRegex(text, regex, source: 'numeric', order: 'DMY');
      if (dmyPayload != null && isMonthAndDay(dmyPayload)) return dmyPayload;
      return payload;
    }
  }

  return _matchDateByRegex(text, _dateWithMonthRegex, monthIsText: true, source: 'named-month') ??
      _matchDateByRegex(text, _dateWithMonthReversedRegex, monthIsText: true, order: 'DMY', source: 'named-month') ??
      _extractCompactDate(text) ??
      _extractPartialDate(text);
}

Map<String, dynamic>? _extractTime(String text) {
  final combined = _extractCombinedDateTime(text);
  if (combined != null) return combined.time;

  final yymmddTime = _extractYYMMDDTime(text);
  if (yymmddTime != null) return yymmddTime;

  final mdTimeMatch = _timeAfterDateRegex.firstMatch(text);
  if (mdTimeMatch != null) {
    return {
      'raw': '${mdTimeMatch[1]}:${mdTimeMatch[2]}',
      'value': _timeValue(mdTimeMatch[1]!, mdTimeMatch[2]!),
    };
  }

  final match = _timeRegex.firstMatch(text);
  if (match == null) return null;
  return {'raw': match[0], 'value': _timeValue(match[1]!, match[2]!)};
}

String _timeValue(String hours, String minutes) => '${hours.padLeft(2, '0')}:${minutes.padLeft(2, '0')}';

({Map<String, dynamic> date, Map<String, dynamic> time})? _extractCombinedDateTime(String text) {
  final match = _dateTimeCombinedRegex.firstMatch(text);
  if (match == null) return null;

  String? year = match[1]!;
  final month = match[2]!;
  final day = match[3]!;

  final monthNum = int.parse(month);
  final dayNum = int.parse(day);
  if (monthNum < 1 || monthNum > 12 || dayNum < 1 || dayNum > 31) return null;

  if (year.length == 2) {
    final yearNum = int.parse(year);
    if (yearNum >= 1 && yearNum <= 12) return null;
  }

  if (year.length <= 2) {
    year = _normalizeYear(year);
  } else if (year.length == 3) {
    year = '1$year';
  }

  final normalizedMonth = _padTwoDigits(month);
  final normalizedDay = _padTwoDigits(day);
  if (year == null || normalizedMonth == null || normalizedDay == null) return null;

  final raw = match[0];
  return (
    date: {
      'raw': raw,
      'value': '$year/$normalizedMonth/$normalizedDay',
      'parts': {'year': year, 'month': normalizedMonth, 'day': normalizedDay},
      'source': 'combined-datetime',
    },
    time: {'raw': raw, 'value': _timeValue(match[4]!, match[5]!)},
  );
}

Map<String, dynamic>? _extractYYMMDDDate(String text) {
  final match = _yymmddTimeRegex.firstMatch(text);
  if (match == null) return null;

  final yy = match[1]!;
  final mm = match[2]!;
  final dd = match[3]!;

  final month = int.parse(mm);
  final day = int.parse(dd);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;

  return _buildDatePayload('$yy$mm$dd', _normalizeYear(yy), mm, dd, 'yymmdd');
}

Map<String, dynamic>? _extractYYMMDDTime(String text) {
  final match = _yymmddTimeRegex.firstMatch(text);
  if (match == null) return null;
  return {'raw': match[0], 'value': _timeValue(match[4]!, match[5]!)};
}

Map<String, dynamic>? _extractCompactDate(String text) {
  final match = _compactDateRegex.firstMatch(text);
  if (match == null) return null;

  final first = int.parse(match[1]!);
  final second = int.parse(match[2]!);
  if (first == 0 || second == 0) return null;

  final int month, day;
  if (first > 12 && second <= 12) {
    day = first;
    month = second;
  } else if (first <= 12) {
    month = first;
    day = second;
  } else {
    return null;
  }

  if (day > 31 || month > 12) return null;

  return _buildDatePayload('${match[1]}${match[2]}', _getCurrentJalaaliYear(), '$month', '$day', 'compact');
}

Map<String, dynamic>? _extractPartialDate(String text) {
  final match = _partialDateRegex.firstMatch(text);
  if (match == null) return null;

  final left = int.parse(match[1]!);
  final right = int.parse(match[2]!);
  if (left == 0 || right == 0) return null;

  var month = left;
  var day = right;

  if (month > 12 && day <= 12) (month, day) = (day, month);
  if (day > 31 && month <= 12) (month, day) = (day, month);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;

  return _buildDatePayload(match[0]!.trim(), _getCurrentJalaaliYear(), '$month', '$day', 'partial');
}

Map<String, dynamic>? _matchDateByRegex(
  String text,
  RegExp regex, {
  bool monthIsText = false,
  String order = 'YMD',
  String? source,
}) {
  final match = regex.firstMatch(text);
  if (match == null) return null;

  final isDmy = order == 'DMY';
  final year = isDmy ? match[3] : match[1];
  final day = isDmy ? match[1] : match[3];
  final month = monthIsText ? _mapMonthName(match[2]) : match[2];
  return _buildDatePayload(match[0]!, year, month, day, source);
}

Map<String, dynamic>? _buildDatePayload(String raw, String? year, String? month, String? day, String? source) {
  final normalizedYear = _normalizeYear(year);
  final normalizedMonth = _padTwoDigits(month);
  final normalizedDay = _padTwoDigits(day);

  if (normalizedYear == null || normalizedMonth == null || normalizedDay == null) return null;

  return {
    'raw': raw,
    'value': '$normalizedYear/$normalizedMonth/$normalizedDay',
    'parts': {'year': normalizedYear, 'month': normalizedMonth, 'day': normalizedDay},
    'source': source,
  };
}

String? _mapMonthName(String? token) {
  final trimmed = (token ?? '').trim();
  if (trimmed.isEmpty) return null;
  return _monthNameMap[trimmed] ?? _monthNameMap[trimmed.replaceFirst(RegExp(r'ماه$', unicode: true), '')];
}

String? _normalizeYear(String? value) {
  final digits = (value ?? '').replaceAll(_nonDigit, '');
  if (digits.isEmpty) return null;
  if (digits.length == 4) return digits;
  if (digits.length == 3) return '1$digits';
  if (digits.length <= 2) {
    final padded = digits.padLeft(2, '0');
    final prefix = int.parse(padded) >= 50 ? '13' : '14';
    return '$prefix$padded';
  }
  return digits.substring(digits.length - 4);
}

String? _padTwoDigits(String? value) {
  final digits = (value ?? '').replaceAll(_nonDigit, '');
  if (digits.isEmpty) return null;
  return digits.padLeft(2, '0');
}

String _normalizeCurrency(String? value) {
  final cleaned = (value ?? '').replaceAll('\u200c', '');
  if (RegExp(r'تو?مان|تومن').hasMatch(cleaned)) return 'تومان';
  return 'ریال';
}

String _getCurrentJalaaliYear() => '${smsExtractorToday().jy}';

typedef _Candidate = ({String raw, num value, String currency, String? polarity, int priority, int index});

Map<String, dynamic>? _extractAmount(String text) {
  final sanitized = text.replaceAll('\u200c', '');
  final candidates = <_Candidate>[];

  num amountOf(String rawNumber) => jsNum(jsNumber(rawNumber.replaceAll(_separators, '')));
  bool isAmount(num value) => !value.isNaN && value > 0;
  String contextBefore(int index) => sanitized.substring(index - 20 < 0 ? 0 : index - 20, index);
  bool isBalance(int index) => _balanceKeywords.any(contextBefore(index).contains);
  bool hasComma(String rawNumber) => rawNumber.contains(_separators);

  // Priority 1: explicit currency suffix
  for (final match in _amountRegex.allMatches(sanitized)) {
    final number = match[1]!;
    final sign = number.startsWith('-')
        ? '-'
        : number.startsWith('+')
            ? '+'
            : null;
    final value = amountOf(number.replaceFirst(RegExp(r'^[+-]'), ''));
    if (!isAmount(value) || isBalance(match.start)) continue;
    candidates.add((
      raw: match[0]!.trim(),
      value: value,
      currency: _normalizeCurrency(match[2]),
      polarity: sign,
      priority: 100,
      index: match.start,
    ));
  }

  // Priority 2: trailing sign (e.g. "3,000,000-")
  for (final match in _trailingSignedAmountRegex.allMatches(sanitized)) {
    final rawNumber = match[1]!;
    final value = amountOf(rawNumber);
    if (!isAmount(value)) continue;
    // Skip if sign is immediately followed by a digit (account number like 2137-800)
    if (match.end < sanitized.length && _digit.hasMatch(sanitized[match.end])) continue;
    if (isBalance(match.start)) continue;
    candidates.add((
      raw: match[0]!.trim(),
      value: value,
      currency: 'ریال',
      polarity: match[2],
      priority: hasComma(rawNumber)
          ? 90
          : value > 1000
              ? 70
              : 30,
      index: match.start,
    ));
  }

  // Priority 3: leading sign (e.g. "-2,200,000")
  for (final match in _signedAmountRegex.allMatches(sanitized)) {
    final rawNumber = match[2]!;
    final value = amountOf(rawNumber);
    if (!isAmount(value)) continue;
    // Skip if preceded by a digit (part of account number like 5098064-1)
    if (match.start > 0 && _digit.hasMatch(sanitized[match.start - 1])) continue;
    if (isBalance(match.start)) continue;
    candidates.add((
      raw: match[0]!.trim(),
      value: value,
      currency: 'ریال',
      polarity: match[1],
      priority: hasComma(rawNumber)
          ? 85
          : value > 1000
              ? 65
              : 25,
      index: match.start,
    ));
  }

  // Priority 4: comma-grouped numbers near transaction keywords
  for (final match in RegExp('(\\d{1,3}(?:[,\u066c]\\d{3})+(?:\\.\\d+)?)').allMatches(sanitized)) {
    final rawNumber = match[1]!;
    final value = amountOf(rawNumber);
    if (!isAmount(value) || isBalance(match.start)) continue;
    final before = contextBefore(match.start);
    final afterEnd = match.end + 20;
    final after = sanitized.substring(match.start, afterEnd > sanitized.length ? sanitized.length : afterEnd);
    final nearKeyword =
        [..._expenseKeywords, ..._incomeKeywords].any((kw) => before.contains(kw) || after.contains(kw));

    final alreadyCaptured = candidates.any((c) => (c.index - match.start).abs() < 3);
    if (alreadyCaptured) continue;

    candidates.add((
      raw: rawNumber,
      value: value,
      currency: 'ریال',
      polarity: null,
      priority: nearKeyword ? 60 : 40,
      index: match.start,
    ));
  }

  if (candidates.isEmpty) return null;

  candidates.sort((a, b) => b.priority != a.priority ? b.priority - a.priority : a.index - b.index);

  final best = candidates.first;
  return {
    'raw': best.raw,
    'value': best.value,
    'currency': best.currency,
    'polarity': best.polarity,
  };
}
