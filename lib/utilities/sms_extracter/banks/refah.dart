// Port of utilities/sms-extracter/banks/refah.js.
import '../helpers.dart';

// بانک رفاه
// حساب315631740
// خرید1,490,000-     |  کارت1,100,000+
// مانده11,452,160
// 10/29-09:16
final BankSmsHandler refah = BankSmsHandler(
  key: 'refah',
  signature: RegExp(r'بانک رفاه'),
  accountPatterns: [accountLinePattern],
  extract: createBankHandler(
    amountPatterns: [
      RegExp(r'^(?<label>(?!حساب|مانده)[^\d\n:]+?)\s*:?\s*(?<amount>\d[\d,]*)(?<sign>[+-])$', multiLine: true),
    ],
    dateTimePatterns: [
      RegExp(r'^(?<month>\d{2})/(?<day>\d{2})-(?<hour>\d{1,2}):(?<minute>\d{2})$', multiLine: true),
    ],
  ),
);
