// Port of utilities/bank-logo.utilities.js.
import '../constants/banks.dart';
import 'sms_extracter/detect_bank.dart';

/// Resource color for wallets that show a bank logo: white in light theme,
/// black in dark ('bank' in the $icon color map).
const String bankLogoColor = 'bank';

/// The bank logo files (components/common/icons/banks/*.icon.vue, extracted to
/// assets/icons/banks); a few banks have no logo file yet.
const Set<String> _bankIcons = {
  'ansar', 'ayandeh', 'blu', 'centeral', 'day', 'eghtesad-novin', 'eghtesad', //
  'ghavamin', 'hekmat', 'iran-zamin', 'karafarin', 'keshavarzi', 'khavarmianeh',
  'kowsar', 'markazi', 'maskan', 'mehr-eghtesad', 'mehr', 'mellat', 'melli',
  'parsian', 'pasargad', 'post-bank', 'post', 'refah', 'resalat', 'saderat',
  'saman', 'sanat-madan', 'sarmayeh', 'sepah', 'shahr', 'shetab', 'sina',
  'tejarat', 'tosee-saderat', 'tosee-taavon', 'tosee', 'tourism', 'unknown',
};

/// The bank with this key (a resource's bankKey), or null.
Map<String, dynamic>? findBankByKey(Object? key) {
  if (key == null || key == '') return null;
  for (final bank in BANKS) {
    if (bank['key'] == key) return bank;
  }
  return null;
}

/// The bank whose card prefix matches (longest prefix wins), or null.
Map<String, dynamic>? findBankByCardNumber(Object? cardNumber) =>
    findBankByKey(detectBankByCardNumber(cardNumber));

/// The bank's logo as a resource icon name, folder-qualified ("banks/melli")
/// so every BaseIcon renders it without a path; '' when the bank has no logo
/// file.
String getBankLogoIcon(Map<String, dynamic>? bank) {
  final icon = bank?['icon'];
  if (icon is! String || icon.isEmpty) return '';
  return _bankIcons.contains(icon) ? 'banks/$icon' : '';
}
