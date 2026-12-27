// Port of utilities/sms-extracter/index.js.
import 'banks/index.dart';
import 'detect_bank.dart';
import 'fallback.dart';
import 'helpers.dart';
import 'wallet_match.dart';

const _fallbackExtractor = 'fallback';

/// Extracts transaction data from a bank SMS:
/// `{type, date, time, amount, account?, bankKey?, extractor?}`.
/// Tries the handler of each detected bank (see detect_bank.dart) and uses the
/// generic fallback extractor when no bank is detected, the bank has no
/// handler yet, or the message does not match the bank's known template.
/// `account` is the (normalized) account number shown in the SMS, or null.
Map<String, dynamic> extractSmsMetadata(Object? rawText, {Object? bankKey, Object? cardNumber}) {
  if (rawText is! String) return buildEmptyResult();

  final trimmed = rawText.trim();
  if (trimmed.isEmpty || isOtpOrPasswordMessage(trimmed)) return buildEmptyResult();

  final normalizedText = normalizeSmsText(trimmed);
  final bankKeys = detectBankCandidates(bankKey: bankKey, cardNumber: cardNumber, normalizedText: normalizedText);

  for (final key in bankKeys) {
    final result = bankHandlersByKey[key]?.extract(normalizedText);
    if (result != null) {
      return {
        ...result,
        'account': extractSmsAccount(normalizedText, [key]),
        'bankKey': key,
        'extractor': key,
      };
    }
  }

  final result = extractWithFallback(trimmed);
  if (result['amount'] == null) return result;
  return {
    ...result,
    'account': extractSmsAccount(normalizedText, bankKeys),
    'bankKey': bankKeys.isEmpty ? null : bankKeys.first,
    'extractor': _fallbackExtractor,
  };
}

/// Picks the wallet a bank SMS belongs to among the wallets reading its
/// sender, by the account number shown in it (see wallet_match.dart).
/// Null when the SMS is for another account.
Map<String, dynamic>? pickSmsWallet(Object? rawText, [List<Map<String, dynamic>> wallets = const []]) {
  if (rawText is! String) return wallets.isEmpty ? null : wallets.first;
  return pickWalletByAccount(normalizeSmsText(rawText.trim()), wallets);
}
