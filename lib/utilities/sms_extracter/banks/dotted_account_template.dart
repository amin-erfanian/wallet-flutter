// Port of utilities/sms-extracter/banks/dotted-account-template.js.
import '../helpers.dart';

// Shared by Pasargad and Resalat:
// 777.888.23230427.1
// +85,000,000
// 07/27_09:25
// مانده: 85,455,000
final List<RegExp> dottedAccountPatterns = [RegExp(r'^(?<account>\d+(?:\.\d+)+)$', multiLine: true)];

final BankSmsExtract extractDottedAccountSms = createBankHandler(
  amountPatterns: [RegExp(r'^(?<sign>[+-])(?<amount>\d[\d,]*)$', multiLine: true)],
  dateTimePatterns: [
    RegExp(r'^(?<month>\d{2})/(?<day>\d{2})_(?<hour>\d{1,2}):(?<minute>\d{2})$', multiLine: true),
  ],
);
