// Port of utilities/sms-extracter/banks/sepah.js.
import '../helpers.dart';

// بانک سپه
// خرید پایانه فروش: 5,000,000     |  واریز به:3130002365775
// حساب :210680218650761           |  مبلغ:85,000,000ریال
// مانده:174,534,963               |  زمان:1404/7/27-9:33
// 7/20-12:11
final BankSmsHandler sepah = BankSmsHandler(
  key: 'sepah',
  signature: RegExp(r'بانک سپه'),
  // A deposit names the receiving account (the wallet's) in واریز به
  accountPatterns: [accountLinePattern, RegExp(r'^واریز به\s*:\s*(?<account>\d+)$', multiLine: true)],
  extract: createBankHandler(
    amountPatterns: [
      RegExp(r'^مبلغ\s*:\s*(?<amount>\d[\d,]*)\s*(?:ریال|تومان)?$', multiLine: true),
      RegExp(r'^(?<label>(?!حساب|مانده|زمان)[^:\n\d]+?)\s*:\s*(?<amount>\d{1,3}(?:,\d{3})+)\s*(?:ریال|تومان)?$', multiLine: true),
    ],
    dateTimePatterns: [
      RegExp(r'^(?:زمان\s*:\s*)?(?:(?<year>\d{4})/)?(?<month>\d{1,2})/(?<day>\d{1,2})-(?<hour>\d{1,2}):(?<minute>\d{2})$', multiLine: true),
    ],
  ),
);
