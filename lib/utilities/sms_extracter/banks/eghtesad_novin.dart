// Port of utilities/sms-extracter/banks/eghtesad-novin.js.
import '../helpers.dart';

// بانک اقتصاد نوین:
// برداشت: 101-800-6321633-1
// -850,000ریال
// مانده:49,621,448ریال
// 3/21-10:09
final BankSmsHandler eghtesadNovin = BankSmsHandler(
  key: 'eghtesad-novin',
  signature: RegExp(r'اقتصاد نوین'),
  // برداشت: 101-800-6321633-1
  accountPatterns: [RegExp(r'^[^\d\n:]+:\s*(?<account>\d+(?:-\d+){2,})$', multiLine: true)],
  extract: createBankHandler(
    amountPatterns: [RegExp(r'^(?<sign>[+-])(?<amount>\d[\d,]*)\s*(?:ریال|تومان)?$', multiLine: true)],
    dateTimePatterns: [
      RegExp(r'^(?<month>\d{1,2})/(?<day>\d{1,2})-(?<hour>\d{1,2}):(?<minute>\d{2})$', multiLine: true),
    ],
  ),
);
