// Port of composables/useMainCurrency.composable.js: currency conversion by
// `valueInRial`, preferring the live rates the application store fetched over
// the constants. [mainCurrencyProvider] = `useMainCurrency()`.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/currencies.dart';
import '../stores/application/application_notifier.dart';
import '../stores/user/user_notifier.dart';
import '../utilities/js_values.dart';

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
