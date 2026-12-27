// Port of utilities/sms-extracter/banks/resalat.js.
import '../helpers.dart';
import 'dotted_account_template.dart';

final BankSmsHandler resalat = BankSmsHandler(
  key: 'resalat',
  accountPatterns: dottedAccountPatterns,
  extract: extractDottedAccountSms,
);
