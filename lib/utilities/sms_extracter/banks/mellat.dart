// Port of utilities/sms-extracter/banks/mellat.js.
import '../helpers.dart';

// حساب9885389910
// برداشت3,011,000
// مانده64,145,104
// 05/07/16-18:12
final BankSmsHandler mellat = BankSmsHandler(
  key: 'mellat',
  accountPatterns: [accountLinePattern],
  extract: createBankHandler(
    amountPatterns: [
      RegExp(r'^(?<label>(?!حساب|مانده)[^\d\n:]+?)\s*:?\s*(?<amount>\d[\d,]*)$', multiLine: true),
    ],
    dateTimePatterns: [
      RegExp(r'^(?<year>\d{2})/(?<month>\d{2})/(?<day>\d{2})-(?<hour>\d{1,2}):(?<minute>\d{2})$', multiLine: true),
    ],
  ),
);
