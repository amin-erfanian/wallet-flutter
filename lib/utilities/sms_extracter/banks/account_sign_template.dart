// Port of utilities/sms-extracter/banks/account-sign-template.js.
import '../helpers.dart';

// Shared by Mehr Eghtesad and Mehr Iran:
// 301970012550959001
// 187,440,000-
// 1404/8/4-1:56
// مانده:395,780,677
final List<RegExp> leadingAccountPatterns = [RegExp(r'^(?<account>\d{8,})$', multiLine: true)];

final BankSmsExtract extractAccountSignSms = createBankHandler(
  amountPatterns: [RegExp(r'^(?<amount>\d[\d,]*)(?<sign>[+-])$', multiLine: true)],
  dateTimePatterns: [
    RegExp(r'^(?<year>\d{4})/(?<month>\d{1,2})/(?<day>\d{1,2})-(?<hour>\d{1,2}):(?<minute>\d{2})$', multiLine: true),
  ],
);
