// Port of utilities/sms-extracter/banks/day.js.
import '../helpers.dart';

// -2,200,000
// 03/28-21:45
// مانده 7,635,150
// خرید
final BankSmsHandler day = BankSmsHandler(
  key: 'day',
  extract: createBankHandler(
    amountPatterns: [RegExp(r'^(?<sign>[+-])(?<amount>\d[\d,]*)$', multiLine: true)],
    dateTimePatterns: [
      RegExp(r'^(?<month>\d{2})/(?<day>\d{2})-(?<hour>\d{1,2}):(?<minute>\d{2})$', multiLine: true),
    ],
  ),
);
