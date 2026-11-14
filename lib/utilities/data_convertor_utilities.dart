// Port of utilities/data-convertor.utilities.js (same names, same output).
import 'dart:math' as math;

String rialToToman(String amount) =>
    amount.isEmpty ? amount : amount.substring(0, amount.length - 1);

final RegExp _thousands = RegExp(r'\B(?=(\d{3})+(?!\d))');

/// Same as JS `value.toString()` for numbers: no trailing ".0" on integers.
String jsNumberToString(Object value) {
  if (value is double) {
    if (value.isFinite && value == value.truncateToDouble() && value.abs() < 1e21) {
      return value.toInt().toString();
    }
    return value.toString();
  }
  return value.toString();
}

String formatNumberWithCommas(Object? value, [int decimalCount = 2]) {
  if (value == null || value == '') return '';
  final stringValue = jsNumberToString(value).replaceAll(',', '');

  final isTrailingDot = stringValue.endsWith('.');
  final parts = stringValue.split('.');
  final intPart = parts[0];
  final dec = parts.length > 1 ? parts[1] : '';
  final formattedInt = intPart.replaceAllMapped(_thousands, (m) => ',');

  final limitedDec = dec.substring(0, math.min(decimalCount, dec.length));

  if (limitedDec.isNotEmpty || isTrailingDot) {
    return '$formattedInt.$limitedDec';
  }
  return formattedInt;
}

/// Decimals an asset amount can have (e.g. 0.00012345 BTC)
const int assetSizeDecimals = 8;

/// `toLocaleString('en-US', {maximumFractionDigits})`
String _toLocaleEn(num number, int maxFractionDigits) {
  var fixed = number.toStringAsFixed(maxFractionDigits);
  if (fixed.contains('.')) {
    fixed = fixed.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  final negative = fixed.startsWith('-');
  if (negative) fixed = fixed.substring(1);
  final parts = fixed.split('.');
  final intPart = parts[0].replaceAllMapped(_thousands, (m) => ',');
  final result = parts.length > 1 ? '$intPart.${parts[1]}' : intPart;
  return negative && result != '0' ? '-$result' : result;
}

num _toNumber(Object? value) {
  if (value is num) return value.isNaN ? 0 : value;
  return num.tryParse(value?.toString() ?? '') ?? 0;
}

String formatAssetSize(Object? value) => _toLocaleEn(_toNumber(value), assetSizeDecimals);

/// Totals in the main currency: rounded down, no decimals
String formatWholeAmount(Object? value) =>
    formatNumberWithCommas(_toNumber(value).floor(), 0);

/// The price of one unit: cheap assets (e.g. SHIB) need more decimals
String formatUnitPrice(Object? value) {
  final number = _toNumber(value);
  final decimals = number.abs() < 1 ? assetSizeDecimals : 2;
  return _toLocaleEn(number, decimals);
}

String? removeCommas(Object? value) => value?.toString().replaceAll(',', '');

({int minutes, int seconds}) convertSecondsToMinutes(int seconds) =>
    (minutes: seconds ~/ 60, seconds: seconds % 60);
