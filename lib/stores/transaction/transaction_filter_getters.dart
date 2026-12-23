// The getters of stores/transaction/getters.js that read the filter store:
// filteredTransactions, groupedTransactionsByDate, transactionTotalReport,
// lastSalaryTransaction (Phase 7).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../utilities/get_formatted_date.dart';
import '../../utilities/js_array.dart';
import '../../utilities/js_values.dart';
import '../../utilities/remove_date_padding_utilities.dart';
import '../filter/filter_notifier.dart';
import 'transaction_notifier.dart';

typedef _Rec = Map<String, dynamic>;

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
List<_Rec> filterTransactions(List<_Rec> transactionList, FilterState filterState) {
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
        if (!categoryIds.contains(categoryId) && categoryId != 'transfer') return false;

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
int _byCreatedAtDesc(_Rec a, _Rec b) {
  final ac = a['createdAt'];
  final bc = b['createdAt'];
  if (bc is! String) return 0;
  return bc.compareTo(ac is String ? ac : 'undefined');
}

typedef DayGroup = ({String date, List<_Rec> transactions, num income, num expense});

/// groupedTransactionsByDate: by (unpadded) day, newest day first.
List<DayGroup> groupTransactionsByDate(List<_Rec> transactions) {
  final grouped = <String, List<_Rec>>{};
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

typedef TypeReport = ({num amount, List<_Rec> transactions, int count});

/// transactionTotalReport: per type, newest first.
Map<String, TypeReport> transactionTotalReportOf(List<_Rec> filtered) {
  final groups = <String, List<_Rec>>{};
  final amounts = <String, num>{};
  for (final transaction in filtered) {
    final type = '${transaction['type']}';
    groups.putIfAbsent(type, () => []).add(transaction);
    amounts[type] = (amounts[type] ?? 0) + jsNumber(transaction['amount']);
  }
  return {
    for (final entry in groups.entries)
      entry.key: (
        amount: jsNum(amounts[entry.key]!),
        transactions: jsSorted(entry.value, (a, b) {
          final da = _comparable(a['date']), db = _comparable(b['date']);
          if (da != null && db != null && da != db) return (db - da).sign;
          return _byCreatedAtDesc(a, b);
        }),
        count: entry.value.length,
      ),
  };
}

final filteredTransactionsProvider = Provider<List<_Rec>>((ref) => filterTransactions(
      ref.watch(transactionProvider.select((s) => s.transactionList)),
      ref.watch(filterProvider),
    ));

final transactionTotalReportProvider =
    Provider<Map<String, TypeReport>>((ref) => transactionTotalReportOf(ref.watch(filteredTransactionsProvider)));

/// lastSalaryTransaction: the newest transaction in the حقوق category, only
/// while lastSalary is the period.
final lastSalaryTransactionProvider = Provider<_Rec?>((ref) {
  final periodKey = ref.watch(filterProvider.select((s) => s.periodType['key']));
  if (periodKey != 'lastSalary') return null;
  _Rec? newest;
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
