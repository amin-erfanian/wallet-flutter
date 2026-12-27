// Port of utilities/sms-extracter/banks/keshavarzi.js.
import '../helpers.dart';

// واریز14,547,800
// مانده27,631,899
// 050730-00:53
// کارت3400*
// bki. ir
final BankSmsHandler keshavarzi = BankSmsHandler(
  key: 'keshavarzi',
  signature: RegExp(r'bki\.\s*ir', caseSensitive: false),
  extract: createBankHandler(
    amountPatterns: [
      RegExp(r'^(?<label>(?!مانده|کارت)[^\d\n:]+?)\s*:?\s*(?<amount>\d[\d,]*)$', multiLine: true),
    ],
    dateTimePatterns: [
      RegExp(r'^(?<year>\d{2})(?<month>\d{2})(?<day>\d{2})-(?<hour>\d{1,2}):(?<minute>\d{2})$', multiLine: true),
    ],
  ),
);
