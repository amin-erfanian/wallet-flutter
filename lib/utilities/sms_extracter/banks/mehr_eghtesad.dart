// Port of utilities/sms-extracter/banks/mehr-eghtesad.js.
import '../helpers.dart';
import 'account_sign_template.dart';

final BankSmsHandler mehrEghtesad = BankSmsHandler(
  key: 'mehr-eghtesad',
  accountPatterns: leadingAccountPatterns,
  extract: extractAccountSignSms,
);
