// Port of constants/credit-wallets.js: credit wallets (کیف اعتباری), "buy
// now, pay later" services. One wallet can hold two separate credits, each
// with its own limit.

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

typedef CreditSettlement = ({int fromDay, int toDay});

/// A predefined service. Picking one fills the add form with these values,
/// all of which the user can change: the services set the limit per user, so
/// the limits here are only starting points, in toman.
class CreditProvider {
  const CreditProvider({
    required this.key,
    required this.name,
    required this.initials,
    required this.tone,
    required this.monthly,
    required this.installment,
    this.settlement = (fromDay: 1, toDay: 5),
  });

  final String key;
  final String name;

  /// The drawn logo's letters, on [tone]: a --check-badge-* color pair (it
  /// has a light and a dark version).
  final String initials;
  final String tone;

  /// The days of the month its bill is paid in, next month's for the monthly
  /// purchases.
  final CreditSettlement settlement;

  // one with isEnabled: false starts switched off, but its values are there
  // once the user switches it on
  final ({bool isEnabled, num? limit}) monthly;
  final ({bool isEnabled, num? limit, List<int> counts}) installment;
}

const List<CreditProvider> creditProviders = [
  CreditProvider(
    key: 'snapppay',
    name: 'اسنپ‌پی',
    initials: 'اس',
    tone: 'collected',
    monthly: (isEnabled: true, limit: 10000000),
    installment: (isEnabled: true, limit: 20000000, counts: [3, 4, 6]),
  ),
  CreditProvider(
    key: 'digipay',
    name: 'دیجی‌پی',
    initials: 'دی',
    tone: 'in_progress',
    monthly: (isEnabled: true, limit: 5000000),
    installment: (isEnabled: false, limit: 100000000, counts: [4, 6, 12]),
  ),
  CreditProvider(
    key: 'torobpay',
    name: 'ترب‌پی',
    initials: 'تر',
    tone: 'entrusted',
    monthly: (isEnabled: false, limit: null),
    installment: (isEnabled: true, limit: 15000000, counts: [4]),
  ),
  CreditProvider(
    key: 'tara',
    name: 'تارا',
    initials: 'تا',
    tone: 'deposited',
    monthly: (isEnabled: true, limit: 3000000),
    installment: (isEnabled: false, limit: 100000000, counts: [9, 12]),
  ),
];

/// "سرویس جدید": a service that isn't predefined, named by the user.
const CreditProvider customCreditProvider = CreditProvider(
  key: customCreditProviderKey,
  name: '',
  initials: '',
  tone: 'returned',
  monthly: (isEnabled: true, limit: null),
  installment: (isEnabled: false, limit: null, counts: []),
);

CreditProvider findCreditProvider(Object? key) =>
    creditProviders.firstWhere((provider) => provider.key == key, orElse: () => customCreditProvider);
