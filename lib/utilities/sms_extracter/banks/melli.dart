// Port of utilities/sms-extracter/banks/melli.js.
import '../helpers.dart';

// بانک ملی ایران
// قسط:11,475,346-        |  298,934,109+
// حساب:31005
// مانده:48,137,655
// 0730-08:34
final BankSmsHandler melli = BankSmsHandler(
  key: 'melli',
  signature: RegExp(r'بانک ملی'),
  // Only the last digits of the account are shown
  accountPatterns: [accountLinePattern],
  extract: createBankHandler(
    amountPatterns: [
      RegExp(r'^(?:(?<label>[^:\n\d]+):)?(?<amount>\d[\d,]*)(?<sign>[+-])$', multiLine: true),
    ],
    dateTimePatterns: [
      RegExp(r'^(?<month>\d{2})(?<day>\d{2})-(?<hour>\d{1,2}):(?<minute>\d{2})$', multiLine: true),
    ],
  ),
);
