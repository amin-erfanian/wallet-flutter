// Port of constants/credit-wallets.js: credit wallets (کیف اعتباری), "buy
// now, pay later" services. One wallet can hold two separate credits, each
// with its own limit.
import 'dart:ui' show Color;

/// Everything bought this month is settled at once, next month.
const String creditMonthly = 'monthly';

/// Each purchase is paid back in a number of monthly installments.
const String creditInstallment = 'installment';

/// CREDIT_KINDS' values, monthly first.
const List<String> creditKinds = [creditMonthly, creditInstallment];

const Map<String, String> creditKindLabels = {
  creditMonthly: 'ماهانه',
  creditInstallment: 'اقساطی',
};

/// Offered in the add form; the user can add any other count.
const List<int> installmentCountOptions = [3, 4, 5, 6];
const int maxInstallmentCount = 60;

const String customCreditProviderKey = 'custom';

// every credit wallet's, where a wallet's icon is shown without its logo
const String creditWalletIcon = 'credit-card';
const String creditWalletColor = 'powder-blue';

/// CREDIT_DUE_ON: the day a purchase's installments, or the monthly debt a
/// wallet is added with, are due, from the next month on. Other monthly
/// purchases are always due on the 1st.
const String dueOnMonthStart = 'month-start';

/// The purchase's own day of the month.
const String dueOnPurchaseDay = 'purchase-day';

const Map<String, String> creditDueOnLabels = {
  dueOnMonthStart: 'اول ماه',
  dueOnPurchaseDay: 'تاریخ خرید',
};

/// A predefined service. Picking one fills the add form with these values,
/// all of which the user can change: the services set the limit per user, so
/// the limits here are only starting points, in toman.
class CreditProvider {
  const CreditProvider({
    required this.key,
    required this.name,
    this.brandLight,
    this.hasTransparentLogo = false,
    required this.monthly,
    required this.installment,
  });

  /// Also its logo's file name, in assets/images/credit-wallet.
  final String key;
  final String name;

  /// brand.bgLight, behind the logo; null for a service without one.
  final Color? brandLight;

  /// The logo has no background of its own, so it's smaller, on a tile.
  final bool hasTransparentLogo;

  // one with isEnabled: false starts switched off, but its values are there
  // once the user switches it on
  final ({bool isEnabled, num? limit}) monthly;
  final ({bool isEnabled, num? limit, List<int> counts}) installment;
}

const List<CreditProvider> creditProviders = [
  CreditProvider(
    key: 'snapppay',
    name: 'اسنپ‌پی',
    brandLight: Color(0xFFE6F4FF),
    monthly: (isEnabled: true, limit: 10000000),
    installment: (isEnabled: true, limit: 20000000, counts: [4]),
  ),
  CreditProvider(
    key: 'digipay',
    name: 'دیجی‌پی',
    brandLight: Color(0xFFEBEBFF),
    monthly: (isEnabled: true, limit: null),
    installment: (isEnabled: false, limit: null, counts: [4, 6]),
  ),
  CreditProvider(
    key: 'torobpay',
    name: 'ترب‌پی',
    brandLight: Color(0xFFEFFBE6),
    hasTransparentLogo: true,
    monthly: (isEnabled: false, limit: null),
    installment: (isEnabled: true, limit: null, counts: [3, 4]),
  ),
  CreditProvider(
    key: 'tara',
    name: 'تارا',
    brandLight: Color(0xFFF7EAF6),
    monthly: (isEnabled: true, limit: null),
    installment: (isEnabled: false, limit: null, counts: [3, 4]),
  ),
  CreditProvider(
    key: 'azkivam',
    name: 'ازکی وام',
    brandLight: Color(0xFFE8EEFF),
    hasTransparentLogo: true,
    monthly: (isEnabled: false, limit: null),
    installment: (isEnabled: true, limit: null, counts: [4]),
  ),
];

/// "سرویس جدید": a service that isn't predefined, named by the user.
const CreditProvider customCreditProvider = CreditProvider(
  key: customCreditProviderKey,
  name: '',
  monthly: (isEnabled: true, limit: null),
  installment: (isEnabled: false, limit: null, counts: []),
);

CreditProvider findCreditProvider(Object? key) =>
    creditProviders.firstWhere((provider) => provider.key == key, orElse: () => customCreditProvider);
