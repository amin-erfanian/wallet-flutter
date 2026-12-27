// Port of utilities/sms-extracter/wallet-match.js.
import 'banks/index.dart';
import 'detect_bank.dart';
import 'helpers.dart';

/// The account number shown in an SMS, read with the pattern of the first
/// detected bank that has one; null when the SMS shows no account.
/// [normalizedText]: see normalizeSmsText; [bankKeys]: see detectBankCandidates.
String? extractSmsAccount(String normalizedText, List<String> bankKeys) {
  for (final bankKey in bankKeys) {
    final patterns = bankHandlersByKey[bankKey]?.accountPatterns;
    if (patterns == null) continue;
    final account = extractAccount(normalizedText, patterns);
    if (account != null) return account;
  }
  return null;
}

// Some banks show only part of the account (e.g. Melli's last 5 digits), so
// the wallet's full number matches when it contains the shown digits
bool _isSameAccount(String walletAccount, String smsAccount) => walletAccount.contains(smsAccount);

/// How well a wallet fits an SMS:
/// - account: the wallet has an account number and the SMS shows it
/// - any: the wallet has no account number, or the SMS shows none
/// - none: the SMS shows another account than the wallet's
enum _Match { none, any, account }

_Match _matchWallet(String normalizedText, Map<String, dynamic> wallet) {
  final walletAccount = normalizeAccountNumber(wallet['accountNumber']);
  if (walletAccount.isEmpty) return _Match.any;

  final smsAccount = extractSmsAccount(
    normalizedText,
    detectBankCandidates(
      bankKey: wallet['bankKey'],
      cardNumber: wallet['cardNumber'],
      normalizedText: normalizedText,
    ),
  );
  if (smsAccount == null) return _Match.any;
  return _isSameAccount(walletAccount, smsAccount) ? _Match.account : _Match.none;
}

/// Picks the wallet an SMS belongs to, among the wallets reading its sender.
/// A wallet whose account number is in the SMS wins; otherwise the first
/// wallet that takes any SMS (no account number set, or none in the SMS).
/// Null when the SMS is for another account.
Map<String, dynamic>? pickWalletByAccount(String normalizedText,
    [List<Map<String, dynamic>> wallets = const []]) {
  Map<String, dynamic>? picked;
  var pickedMatch = _Match.none;
  for (final wallet in wallets) {
    final match = _matchWallet(normalizedText, wallet);
    if (match.index > pickedMatch.index) {
      picked = wallet;
      pickedMatch = match;
    }
    if (pickedMatch == _Match.account) break;
  }
  return picked;
}
