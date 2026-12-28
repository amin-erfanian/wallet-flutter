// The getters of stores/transaction/getters.js that read the filter store:
// filteredTransactions, groupedTransactionsByDate, lastSalaryTransaction
// (Phase 7).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/transfer_categories.dart';
import '../../utilities/get_formatted_date.dart';
import '../../utilities/js_array.dart';
import '../../utilities/js_values.dart';
import '../../utilities/remove_date_padding_utilities.dart';
import '../../utilities/transaction_balance_utilities.dart';
import '../filter/filter_notifier.dart';
import 'transaction_notifier.dart';

/// jalaaliDateToComparable, NaN-tolerant (JS comparisons with NaN are false).
int? _comparable(Object? date) {
  try {
    return jalaaliDateToComparable('$date');
  } catch (_) {
    return null;
  }
}

/// filteredTransactions: the transactions of the checked wallets (contacts
/// always pass), checked categories (and transfers), checked types, in the
/// filter's date range (any date for fromStart). No date yet: nothing.
List<Rec> filterTransactions(List<Rec> transactionList, FilterState filterState) {
  final date = filterState.date;
  if (!jsTruthy(date['from'])) return const [];
  final isFromStartPeriod = filterState.periodType['key'] == 'fromStart';
  final resourceIds = filterState.resourceIds.toSet();
  final categoryIds = filterState.categoryIds.toSet();
  final types = filterState.types.toSet();
  final from = _comparable(date['from']);
  final to = _comparable(date['to']);

  return [
    for (final transaction in transactionList)
      if (() {
        final resource = transaction['resource'] as Map?;
        final isContactResource = transaction['resourceType'] == 'contact' || jsTruthy(resource?['phone']);
        if (!isContactResource && !resourceIds.contains(resource?['id'])) return false;

        final categoryId = (transaction['category'] as Map?)?['id'];
        // a transfer with a contact has its own items there, one between the
        // user's wallets only the transfer type
        Object? contactTransferId;
        if (categoryId == 'transfer') {
          for (final part in getTransferParts(transaction)) {
            if (CONTACT_TRANSFER_CATEGORIES.contains(part.category)) contactTransferId ??= part.category['id'];
          }
        }
        final isWalletTransfer = categoryId == 'transfer' && contactTransferId == null;
        if (!isWalletTransfer && !categoryIds.contains(contactTransferId ?? categoryId)) return false;

        if (!types.contains(transaction['type'])) return false;

        if (!isFromStartPeriod) {
          final at = _comparable(transaction['date']);
          if (at == null || from == null || to == null || at < from || at > to) return false;
        }
        return true;
      }())
        transaction,
  ];
}

/// Within a day: the latest recorded first (b.createdAt?.localeCompare(a.createdAt)).
int _byCreatedAtDesc(Rec a, Rec b) {
  final ac = a['createdAt'];
  final bc = b['createdAt'];
  if (bc is! String) return 0;
  return bc.compareTo(ac is String ? ac : 'undefined');
}

typedef DayGroup = ({String date, List<Rec> transactions, num income, num expense});

/// groupedTransactionsByDate: by (unpadded) day, newest day first.
List<DayGroup> groupTransactionsByDate(List<Rec> transactions) {
  final grouped = <String, List<Rec>>{};
  final income = <String, num>{};
  final expense = <String, num>{};
  for (final transaction in transactions) {
    final date = removeDatePadding('${transaction['date']}');
    grouped.putIfAbsent(date, () => []).add(transaction);
    final amount = jsNumber(transaction['amount']);
    if (transaction['type'] == 'income') income[date] = (income[date] ?? 0) + amount;
    if (transaction['type'] == 'expense') expense[date] = (expense[date] ?? 0) + amount;
  }
  final dates = jsSorted(grouped.keys, (a, b) {
    final da = _comparable(a), db = _comparable(b);
    if (da == null || db == null) return 0;
    return (db - da).sign;
  });
  return [
    for (final date in dates)
      (
        date: date,
        transactions: jsSorted(grouped[date]!, _byCreatedAtDesc),
        income: jsNum(income[date] ?? 0),
        expense: jsNum(expense[date] ?? 0),
      ),
  ];
}

final filteredTransactionsProvider = Provider<List<Rec>>((ref) => filterTransactions(
      ref.watch(transactionProvider.select((s) => s.transactionList)),
      ref.watch(filterProvider),
    ));

/// lastSalaryTransaction: the newest transaction in the حقوق category, only
/// while lastSalary is the period.
final lastSalaryTransactionProvider = Provider<Rec?>((ref) {
  final periodKey = ref.watch(filterProvider.select((s) => s.periodType['key']));
  if (periodKey != 'lastSalary') return null;
  Rec? newest;
  for (final transaction in ref.watch(transactionProvider.select((s) => s.transactionList))) {
    if ((transaction['category'] as Map?)?['name'] != 'حقوق') continue;
    if (newest == null) {
      newest = transaction;
      continue;
    }
    final current = _comparable(transaction['date']);
    final newestDate = _comparable(newest['date']);
    if (current == null || newestDate == null) continue;
    if (current > newestDate) {
      newest = transaction;
    } else if (current == newestDate && '${transaction['createdAt']}'.compareTo('${newest['createdAt']}') > 0) {
      newest = transaction;
    }
  }
  return newest;
});
