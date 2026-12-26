// The contact balance helpers of views/tools/debt/debt.vue and
// single-debt.vue (contactConsolidatedBalances, contactTotalBalanceMap,
// nextDue): a contact's balance per currency from its transfers (keyed by
// the currency's English code) and its old debt records (keyed by name),
// with rial and toman joined into the main currency.
import '../composables/use_main_currency.dart';
import '../constants/currencies.dart';
import '../constants/jalaali_data.dart';
import '../stores/debt/debt_notifier.dart' show DebtGroup;
import 'data_convertor_utilities.dart';
import 'js_values.dart';
import 'loan_overview_utilities.dart' show daysFromToday;

typedef _Rec = Map<String, dynamic>;

/// One currency of a contact's balance: negative is what the user owes.
typedef ConsolidatedBalance = ({
  String currency,
  num amount,
  String amountText,
  String currencyName,
  String statusText,
});

final Map<Object?, Object?> _currencyNameByEn = {for (final c in currencies) c['en']: c['name']};

/// A currency's Persian name from its English code ('IRT' → تومان).
String findCurrencyFaName(Object? enKey) {
  if (!jsTruthy(enKey)) return '';
  for (final c in currencies) {
    if (c['en'] == enKey) return '${c['name']}';
  }
  return '$enKey';
}

String _normalizeCurrencyKey(Object? key) {
  if (!jsTruthy(key)) return '';
  if (key == 'IRR' || key == 'ریال') return 'IRR';
  if (key == 'IRT' || key == 'تومان') return 'IRT';
  return '$key';
}

num _number(Object? v) {
  final n = jsNumber(v ?? 0);
  return n.isNaN ? 0 : n;
}

/// contactConsolidatedBalances: rial and toman as one balance in the main
/// currency, then each other currency. [debtWord] / [claimWord] are the
/// status words (بدهی / طلب on the debts page, بدهکار / طلبکار on a
/// contact's page). [useMainConversion]: convertToMainCurrency (the contact
/// page) instead of convertToCurrency to the main currency or تومان.
List<ConsolidatedBalance> contactConsolidatedBalances(
  _Rec? contact,
  Map<Object?, DebtGroup> groupedDebts,
  MainCurrency main, {
  String debtWord = 'بدهی',
  String claimWord = 'طلب',
  bool useMainConversion = false,
}) {
  if (contact == null || !jsTruthy(contact['id'])) return const [];

  final balances = <String, num>{};
  final transferBalance = contact['balance'];
  if (transferBalance is Map) {
    for (final entry in transferBalance.entries) {
      final key = _normalizeCurrencyKey(entry.key);
      if (key.isEmpty) continue;
      balances[key] = (balances[key] ?? 0) + _number(entry.value);
    }
  }
  for (final legacy in groupedDebts[contact['id']]?.balances ?? const <({String currency, int debtCount, num balance})>[]) {
    final key = _normalizeCurrencyKey(legacy.currency);
    if (key.isEmpty) continue;
    balances[key] = (balances[key] ?? 0) + _number(legacy.balance);
  }

  final mainName = main.mainCurrency?['name'];
  num toMain(num amount, String from) => useMainConversion
      ? main.convertToMainCurrency(amount, from)
      : main.convertToCurrency(amount, from, jsTruthy(mainName) ? mainName : 'تومان');

  final results = <ConsolidatedBalance>[];
  final irrAmount = balances['IRR'] ?? 0;
  final irtAmount = balances['IRT'] ?? 0;
  if (irrAmount != 0 || irtAmount != 0) {
    final irrFaName = findCurrencyFaName('IRR');
    final irtFaName = findCurrencyFaName('IRT');
    final irrConverted = toMain(irrAmount.abs(), irrFaName);
    final irtConverted = toMain(irtAmount.abs(), irtFaName);
    final total = jsNum((irrAmount < 0 ? -irrConverted : irrConverted) + (irtAmount < 0 ? -irtConverted : irtConverted));
    if (total != 0) {
      final name = jsTruthy(mainName) ? '$mainName' : irrFaName;
      results.add((
        currency: name,
        amount: total,
        amountText: formatNumberWithCommas(jsNum(total.abs())),
        currencyName: name,
        statusText: total < 0 ? debtWord : claimWord,
      ));
    }
    balances.remove('IRR');
    balances.remove('IRT');
  }

  for (final entry in balances.entries) {
    final amount = jsNum(entry.value);
    if (amount == 0) continue;
    results.add((
      currency: entry.key,
      amount: amount,
      amountText: formatNumberWithCommas(jsNum(amount.abs())),
      currencyName: findCurrencyFaName(entry.key),
      statusText: amount < 0 ? debtWord : claimWord,
    ));
  }
  return results;
}

/// contactTotalBalanceMap[contact.id]: every balance in the main currency
/// (or تومان), the old debts' by their currency name, the transfers' by
/// their code (an unknown code is left out).
num contactTotalInMain(_Rec contact, Map<Object?, DebtGroup> groupedDebts, MainCurrency main) {
  final mainName = main.mainCurrency?['name'];
  final target = jsTruthy(mainName) ? mainName : 'تومان';
  num total = 0;
  for (final legacy in groupedDebts[contact['id']]?.balances ?? const <({String currency, int debtCount, num balance})>[]) {
    total += main.convertToCurrency(_number(legacy.balance), legacy.currency, target);
  }
  final balance = contact['balance'];
  if (balance is Map) {
    for (final entry in balance.entries) {
      final name = _currencyNameByEn[entry.key];
      if (name == null) continue;
      total += main.convertToCurrency(_number(entry.value), name, target);
    }
  }
  return jsNum(total);
}

/// A contact's dues: a list, or a single one from older versions.
List<_Rec> normalizeDues(Object? dues) {
  if (dues is List) return [for (final d in dues) if (d is Map) Map<String, dynamic>.from(d)];
  if (dues is Map) return [Map<String, dynamic>.from(dues)];
  return const [];
}

/// The nearest settlement due date still ahead, else the last one passed:
/// "10 دی" with its days from today.
({String text, int days, bool isLate})? nextDueOf(_Rec contact, {DateTime? now}) {
  final dated = [
    for (final due in normalizeDues(contact['dues']))
      if (jsTruthy(due['date'])) (date: '${due['date']}', days: daysFromToday('${due['date']}', now: now)),
  ];
  if (dated.isEmpty) return null;

  final ahead = [for (final d in dated) if (d.days >= 0) d];
  final due = ahead.isNotEmpty
      ? ahead.reduce((a, b) => b.days < a.days ? b : a)
      : dated.reduce((a, b) => b.days > a.days ? b : a);
  final parts = due.date.split('/').map((s) => int.tryParse(s) ?? 0).toList();
  final month = parts.length > 1 ? parts[1] : 0;
  final day = parts.length > 2 ? parts[2] : 0;
  return (
    text: '$day ${month >= 1 && month <= 12 ? JALAALI_MONTH_NAMES[month - 1] : 'undefined'}',
    days: due.days,
    isLate: due.days <= 0,
  );
}
