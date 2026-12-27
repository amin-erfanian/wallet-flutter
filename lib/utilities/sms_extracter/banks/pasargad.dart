// Port of utilities/sms-extracter/banks/pasargad.js.
import '../helpers.dart';
import 'dotted_account_template.dart';

final BankSmsHandler pasargad = BankSmsHandler(
  key: 'pasargad',
  accountPatterns: dottedAccountPatterns,
  extract: extractDottedAccountSms,
);
