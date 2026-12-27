// Port of utilities/sms-extracter/banks/tejarat.js.
import '../helpers.dart';

// *بانک تجارت*
// حساب: 0142098466465
// برداشت: 1,000,000 ریال
// از طریق: شتاب
// مانده: 279,854 ریال
// 1405/07/30
// 11:00
final BankSmsHandler tejarat = BankSmsHandler(
  key: 'tejarat',
  signature: RegExp(r'بانک تجارت'),
  accountPatterns: [accountLinePattern],
  extract: createBankHandler(
    amountPatterns: [
      RegExp(r'^(?<label>(?!حساب|مانده)[^:\n\d]+):\s*(?<amount>\d[\d,]*)\s*(?:ریال|تومان)?$', multiLine: true),
    ],
    dateTimePatterns: [
      RegExp(r'^(?<year>\d{4})/(?<month>\d{1,2})/(?<day>\d{1,2})\n(?<hour>\d{1,2}):(?<minute>\d{2})$', multiLine: true),
    ],
  ),
);
