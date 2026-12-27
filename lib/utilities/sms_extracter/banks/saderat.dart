// Port of utilities/sms-extracter/banks/saderat.js.
import '../helpers.dart';

// پایانه فروش: 500,000-     |  انتقال: 50,000,000+  |  پایانه فروش: -5,150,000
// حساب:93002
// مانده:10,408,932
// 0729 - 11:55  (month, day)
final BankSmsHandler saderat = BankSmsHandler(
  key: 'saderat',
  // Only part of the account is shown
  accountPatterns: [accountLinePattern],
  extract: createBankHandler(
    amountPatterns: [
      RegExp(r'^(?<label>(?!حساب|مانده)[^:\n\d]+):\s*(?<amount>\d[\d,]*)(?<sign>[+-])$', multiLine: true),
      RegExp(r'^(?<label>(?!حساب|مانده)[^:\n\d]+):\s*(?<sign>[+-])(?<amount>\d[\d,]*)$', multiLine: true),
    ],
    dateTimePatterns: [
      RegExp(r'^(?<month>\d{2})(?<day>\d{2})\s*-\s*(?<hour>\d{1,2}):(?<minute>\d{2})$', multiLine: true),
    ],
  ),
);
