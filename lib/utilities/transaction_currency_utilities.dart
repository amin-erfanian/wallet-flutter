// Port of utilities/transaction-currency.utilities.js (1.25).
import 'js_values.dart';

// A contact has a phone or shared transactions; anything else picked as a
// side of a transaction is a wallet
bool _isWallet(Object? entity) =>
    entity is Map && !(jsTruthy(entity['phone']) || jsTruthy(entity['sharedTransactionIds']));

/// Why a wallet can't be used where only this currency is allowed (e.g. an
/// installment's transaction must be in the loan's currency), or '' when it
/// can. No currency to force, or a contact, is always fine.
String getWalletCurrencyError(Object? wallet, String? forceCurrency) {
  if (!jsTruthy(forceCurrency) || !_isWallet(wallet)) return '';
  final currency = (wallet as Map)['currency'];
  if (!jsTruthy(currency)) return '';
  if (currency == forceCurrency) return '';
  return '«${wallet['name']}» به $currency است؛ این تراکنش باید با کیف پولی به $forceCurrency ثبت شود.';
}

/// The first wallet of the transaction in the wrong currency, as a message.
String getTransactionCurrencyError(Map<String, dynamic> transaction, String? forceCurrency) {
  final resourceError = getWalletCurrencyError(transaction['resource'], forceCurrency);
  return resourceError.isNotEmpty ? resourceError : getWalletCurrencyError(transaction['destination'], forceCurrency);
}
