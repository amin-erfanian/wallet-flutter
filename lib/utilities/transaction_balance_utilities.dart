// Port of utilities/transaction-balance.utilities.js: what a transfer counts
// as in the statistics and how it changes the user's wallets; and the
// per-currency balances of a day (getCurrencyBalances), the same in the
// transactions page and the titled list.
import '../components/shared/day_currencies_sheet.dart' show CurrencyBalance;
import '../composables/use_main_currency.dart';
import '../constants/transfer_categories.dart';
import 'data_convertor_utilities.dart';
import 'js_array.dart';
import 'js_values.dart';

typedef TransferPart = ({Map<String, dynamic> category, num amount});

num _number(Object? value) {
  final n = jsNumber(value);
  return n.isNaN ? 0 : n;
}

/// getPartyType: the stored side type, else a contact by its phone / shared
/// transactions.
String? transactionPartyType(Map<String, dynamic> transaction, String endpoint) {
  final stored = transaction['${endpoint}Type'];
  if (jsTruthy(stored)) return '$stored';
  final party = transaction[endpoint];
  if (party is! Map) return null;
  if (party['type'] == 'contact') return 'contact';
  return jsTruthy(party['phone']) || jsTruthy(party['sharedTransactionIds']) ? 'contact' : 'wallet';
}

/// What a transfer is counted as, with the amount of each in the
/// transaction's currency: wallet → wallet moves nothing, contact → wallet is
/// an income and wallet → contact an expense. A commission paid from a wallet
/// is an expense of its own.
List<TransferPart> getTransferParts(Map<String, dynamic> transaction) {
  final sourceType = transactionPartyType(transaction, 'resource') ?? 'wallet';
  final destinationType = transactionPartyType(transaction, 'destination') ?? 'wallet';
  final amount = _number(transaction['amount']);
  final fee = sourceType == 'wallet' && jsTruthy(transaction['hasCommission'])
      ? _number(removeCommas(transaction['commissionAmount']))
      : 0;
  return [
    if (sourceType == 'contact' && destinationType == 'wallet') (category: FROM_CONTACT, amount: amount),
    if (sourceType == 'wallet' && destinationType == 'contact') (category: TO_CONTACT, amount: amount),
    if (fee != 0) (category: TRANSFER_FEE, amount: fee),
  ];
}

/// The contact of a transfer between a wallet and a contact
Map? getTransferContact(Map<String, dynamic> transaction) {
  final id = getTransferParts(transaction).firstOrNull?.category['id'];
  if (id == FROM_CONTACT['id']) return transaction['resource'] as Map?;
  if (id == TO_CONTACT['id']) return transaction['destination'] as Map?;
  return null;
}

/// How a transfer changes the money in the user's wallets, in the
/// transaction's currency
num getTransferBalanceChange(Map<String, dynamic> transaction) {
  num change = 0;
  for (final part in getTransferParts(transaction)) {
    change += part.category['type'] == 'income' ? part.amount : -part.amount;
  }
  return change;
}

Object? getTransactionCurrency(Map<String, dynamic> transaction) {
  for (final v in [
    transaction['currency'],
    (transaction['resource'] as Map?)?['currency'],
    (transaction['destination'] as Map?)?['currency'],
  ]) {
    if (jsTruthy(v)) return v;
  }
  return null;
}

/// getCurrencyBalances: income, expense and balance per currency (transfers
/// by their balance change), the most spent first. Toman and rial count as
/// the main one of the two, in its unit ([main] null: as stored).
List<CurrencyBalance> currencyBalancesOf(List<Map<String, dynamic>> transactions, [MainCurrency? main]) {
  num shownAmount(Object? amount, Object? storedCurrency) {
    final n = main == null ? jsNumber(amount) : jsNumber(main.toMainUnit(amount, storedCurrency).amount);
    return n.isNaN ? 0 : n;
  }

  final income = <String, num>{};
  final expense = <String, num>{};
  final order = <String>[];
  for (final t in transactions) {
    final storedCurrency = getTransactionCurrency(t);
    final currency = '${main == null ? storedCurrency : main.mainUnitOf(storedCurrency)}';
    if (!income.containsKey(currency)) {
      order.add(currency);
      income[currency] = 0;
      expense[currency] = 0;
    }
    final amount = shownAmount(t['amount'], storedCurrency);
    if (t['type'] == 'income') {
      income[currency] = income[currency]! + amount;
    } else if (t['type'] == 'expense') {
      expense[currency] = expense[currency]! + amount;
    } else if (t['type'] == 'transfer') {
      final change = shownAmount(getTransferBalanceChange(t), storedCurrency);
      if (change > 0) income[currency] = income[currency]! + change;
      if (change < 0) expense[currency] = expense[currency]! - change;
    }
  }
  final list = [
    for (final c in order)
      (currency: c, income: jsNum(income[c]!), expense: jsNum(expense[c]!), balance: jsNum(income[c]! - expense[c]!)),
  ];
  return jsSorted(list, (a, b) {
    if (b.expense != a.expense) return (b.expense - a.expense).sign.toInt();
    return (b.balance - a.balance).sign.toInt();
  });
}
