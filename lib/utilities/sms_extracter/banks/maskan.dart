// Port of utilities/sms-extracter/banks/maskan.js.
import '../helpers.dart';

// واریز:+7,500,000     |  خرید:-7,516,000
// حساب:710059970297
// مانده:7,629,957
// 0720-12:02
final BankSmsHandler maskan = BankSmsHandler(
  key: 'maskan',
  accountPatterns: [accountLinePattern],
  extract: createBankHandler(
    amountPatterns: [
      RegExp(r'^(?<label>(?!حساب|مانده)[^:\n\d]+):\s*(?<sign>[+-])(?<amount>\d[\d,]*)$', multiLine: true),
    ],
    dateTimePatterns: [
      RegExp(r'^(?<month>\d{2})(?<day>\d{2})-(?<hour>\d{1,2}):(?<minute>\d{2})$', multiLine: true),
    ],
  ),
);
