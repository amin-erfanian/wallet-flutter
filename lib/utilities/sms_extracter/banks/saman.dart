// Port of utilities/sms-extracter/banks/saman.js.
import '../helpers.dart';

// بانک سامان
// برداشت مبلغ 11,250,000 انتقال وجه
// از 2137-800-5098064-1
// مانده 503,043,500
// 1405/4/11
// 21:55:37
final BankSmsHandler saman = BankSmsHandler(
  key: 'saman',
  signature: RegExp(r'بانک سامان'),
  // از 2137-800-5098064-1
  accountPatterns: [RegExp(r'^(?:از|به)\s*(?<account>\d+(?:-\d+){2,})$', multiLine: true)],
  extract: createBankHandler(
    amountPatterns: [RegExp(r'^(?<label>[^\d\n]+?)\s*مبلغ\s*(?<amount>\d[\d,]*)', multiLine: true)],
    dateTimePatterns: [
      RegExp(r'^(?<year>\d{4})/(?<month>\d{1,2})/(?<day>\d{1,2})\n(?<hour>\d{1,2}):(?<minute>\d{2})(?::\d{2})?$', multiLine: true),
    ],
  ),
);
