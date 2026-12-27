// Port of composables/useMainCurrency.composable.js: currency conversion by
// `valueInRial`, preferring the live rates the application store fetched over
// the constants. [mainCurrencyProvider] = `useMainCurrency()`.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/currencies.dart';
import '../stores/application/application_notifier.dart';
import '../stores/user/user_notifier.dart';
import '../utilities/data_convertor_utilities.dart';
import '../utilities/js_values.dart';

const _rialToman = ['تومان', 'ریال'];

class MainCurrency {
  const MainCurrency({required this.mainCurrency, this.updatedCurrencies = const []});

  /// The user's main currency (user store `currency`), or null.
  final Map<String, dynamic>? mainCurrency;

  /// applicationStore.currencies (live rates), may be empty.
  final List<Map<String, dynamic>> updatedCurrencies;

  Map<String, dynamic>? _getCurrencyInfo(Object? currencyName) {
    for (final c in updatedCurrencies) {
      if (c['name'] == currencyName) return c;
    }
    // Fallback to constants
    for (final c in currencies) {
      if (c['name'] == currencyName) return c;
    }
    return null;
  }

  num convertToCurrency(num amount, Object? fromCurrencyName, Object? toCurrencyName) {
    if (!jsTruthy(amount) || !jsTruthy(fromCurrencyName) || !jsTruthy(toCurrencyName)) return 0;

    // If same currency, no conversion needed
    if (fromCurrencyName == toCurrencyName) return amount;

    final fromCurrency = _getCurrencyInfo(fromCurrencyName);
    final toCurrency = _getCurrencyInfo(toCurrencyName);

    if (fromCurrency == null || toCurrency == null) return amount;
    final fromRate = fromCurrency['valueInRial'];
    final toRate = toCurrency['valueInRial'];
    if (!jsTruthy(fromRate) || !jsTruthy(toRate)) return amount;

    // Convert: amount * (fromCurrency.valueInRial / toCurrency.valueInRial)
    return jsNum(amount * jsNumber(fromRate) / jsNumber(toRate));
  }

  num convertToMainCurrency(num amount, Object? fromCurrencyName) {
    final main = mainCurrency;
    if (main == null) return amount;
    return convertToCurrency(amount, fromCurrencyName, main['name']);
  }

  /// An amount as it's shown: toman and rial are one money in two units, so
  /// one held in the unit that isn't the main currency shows in the main one
  /// (a toman wallet shows rial, ×10, once rial is the main currency). Other
  /// currencies, and amounts already in the main unit, are left as they are.
  /// Only for showing: what's stored keeps its own unit.
  ({Object? amount, Object? currency}) toMainUnit(Object? amount, Object? currencyName) {
    final mainName = mainCurrency?['name'];
    final isOtherUnit =
        _rialToman.contains(currencyName) && _rialToman.contains(mainName) && currencyName != mainName;

    if (!isOtherUnit) return (amount: amount, currency: currencyName);

    // typed amounts can carry commas
    final n = jsNumber('${amount ?? 0}'.replaceAll(',', ''));
    return (
      amount: convertToCurrency(n.isNaN ? 0 : n, currencyName, mainName),
      currency: mainName,
    );
  }

  /// toMainUnit(...).amount as a number (0 when it isn't one).
  num mainUnitAmount(Object? amount, Object? currencyName) {
    final shown = toMainUnit(amount, currencyName).amount;
    final n = shown is num ? shown : jsNumber(shown);
    return n.isNaN ? 0 : n;
  }

  /// toMainUnit(0, currency).currency: the unit [currencyName] is shown in.
  Object? mainUnitOf(Object? currencyName) => toMainUnit(0, currencyName).currency;

  /// The unit [currencyName] is shown in, or [currencyName] itself
  /// (`toMainUnit(0, c).currency || c`).
  String shownUnitOf(Object? currencyName) {
    final shown = mainUnitOf(currencyName);
    return jsTruthy(shown) ? '$shown' : '${currencyName ?? ''}';
  }

  /// A typed amount (commas allowed) from one unit to another, rounded to
  /// cents and typed back with commas; empty or same-unit values as they are
  /// (the forms' convertAmount / toWalletUnit).
  Object? convertTypedAmount(Object? value, Object? from, Object? to) {
    // a transaction without a currency has nothing to convert (it isn't 0)
    if (!jsTruthy(value) || !jsTruthy(from) || !jsTruthy(to) || from == to) return value;
    final n = jsNumber(removeCommas('$value'));
    final converted = convertToCurrency(n.isNaN ? 0 : n, from, to);
    return formatNumberWithCommas(jsNumberToString(jsNum(jsRound(converted * 100) / 100)));
  }
}

final mainCurrencyProvider = Provider<MainCurrency>((ref) {
  final user = ref.watch(userProvider);
  final updated = ref.watch(applicationProvider.select((s) => s.currencies));
  final currency = user.data['currency'];
  return MainCurrency(
    mainCurrency: currency is Map ? Map<String, dynamic>.from(currency) : null,
    updatedCurrencies: updated,
  );
});
