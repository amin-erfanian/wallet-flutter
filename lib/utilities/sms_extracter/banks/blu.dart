// Port of utilities/sms-extracter/banks/blu.js.
import '../helpers.dart';

// بلو
// برداشت پول
// محمدامین عزیز، 30,000 ریال از حساب شما پرید.
// موجودی: 60,891,880 ریال
// 16:39
// 1404.09.10
final BankSmsHandler blu = BankSmsHandler(
  key: 'blu',
  signature: RegExp(r'^بلو$', multiLine: true),
  extract: createBankHandler(
    // The title line (e.g. برداشت پول) gives the type; the amount is in the
    // sentence under it, so the balance line never matches
    amountPatterns: [
      RegExp(r'^(?<label>[^\d\n]+)\n(?!موجودی)[^\d\n]*?(?<amount>\d[\d,]*)\s*(?:ریال|تومان)', multiLine: true),
    ],
    dateTimePatterns: [
      RegExp(r'^(?<hour>\d{1,2}):(?<minute>\d{2})\n(?<year>\d{4})\.(?<month>\d{1,2})\.(?<day>\d{1,2})$', multiLine: true),
    ],
  ),
);
