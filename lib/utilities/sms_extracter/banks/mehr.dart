// Port of utilities/sms-extracter/banks/mehr.js.
import '../helpers.dart';
import 'account_sign_template.dart';

// قرض الحسنه مهر ایران
// 100326809042
// 901,000-   |  40,000,000+
// 1405/7/16-10:47
// مانده:3,820,131
final BankSmsHandler mehr = BankSmsHandler(
  key: 'mehr',
  accountPatterns: leadingAccountPatterns,
  extract: extractAccountSignSms,
);
