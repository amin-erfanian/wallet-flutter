// Port of components/shared/titled-transaction-list.vue: a full page of
// transactions grouped by day (newest first; within a day the newest added
// first), five days at a time, more as the end comes into view. Each day
// shows its balance in the main currency (+ "(جزییات)" per currency when it
// has several). A transaction opens the edit sheet.
// The header (in the [headerBackground] palette colour, else primary) has a
// [corner] slot, the back arrow, an [amount] slot, the title and the filter.
// Used for a wallet's page here; the dashboard, budgets and the
// transactions page use it in later phases.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../composables/use_main_currency.dart';
import '../../constants/palette.dart';
import '../../stores/transaction/transaction_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/get_formatted_date.dart';
import '../../utilities/js_array.dart';
import '../../utilities/js_values.dart';
import '../common/base/base_icon.dart';
import 'day_currencies_sheet.dart';
import '../view_component/transactions/edit_transaction/edit_transaction.dart';
import '../view_component/transactions/transaction_detailed_component.dart';

typedef _Group = ({String date, List<Map<String, dynamic>> transactions});

const int _batchSize = 5;

/// `colors[name].code` ('#e24040') as a colour.
Color? paletteColor(Object? name) {
  final code = colors['$name']?['code'];
  if (code is! String || !code.startsWith('#')) return null;
  return Color(int.parse('FF${code.substring(1)}', radix: 16));
}

class TitledTransactionList extends ConsumerStatefulWidget {
  const TitledTransactionList({
    super.key,
    required this.title,
    required this.filter,
    required this.transactions,
    required this.onClose,
    this.headerBackground = '',
    this.corner,
    this.amount,
    this.header,
    this.backgroundColor,
    this.contentPadding,
  });

  final String title;
  final String filter;
  final List<Map<String, dynamic>> transactions;

  /// `page:close` (the back arrow)
  final VoidCallback onClose;
  final String headerBackground;
  final Widget? corner;
  final Widget? amount;

  /// The default slot: replaces the whole header (the most-spent widget's
  /// category header).
  final Widget? header;

  /// The page's background under the day cards (the detail pages use
  /// surface; the empty state is then transparent too).
  final Color? backgroundColor;

  /// The list's padding (.transactions__content), vertical space(2) by default.
  final EdgeInsets? contentPadding;

  @override
  ConsumerState<TitledTransactionList> createState() => _TitledTransactionListState();
}

class _TitledTransactionListState extends ConsumerState<TitledTransactionList> {
  late List<_Group> _groups = _group(widget.transactions);
  int _currentIndex = 0;

  @override
  void didUpdateWidget(TitledTransactionList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.transactions, widget.transactions)) {
      _groups = _group(widget.transactions);
      // reset pagination when transactions change
      _currentIndex = 0;
    }
  }

  static _Group _entry(String date, List<Map<String, dynamic>> list) => (date: date, transactions: list);

  static List<_Group> _group(List<Map<String, dynamic>> txs) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final t in txs) {
      grouped.putIfAbsent('${t['date']}', () => []).add(t);
    }
    final entries = [
      for (final e in grouped.entries)
        _entry(
          e.key,
          jsSorted(e.value, (a, b) {
            final ac = a['createdAt'];
            final bc = b['createdAt'];
            // b.createdAt?.localeCompare(a.createdAt): undefined → NaN → "equal"
            if (bc is! String || ac is! String) return 0;
            return bc.compareTo(ac);
          }),
        ),
    ];
    return jsSorted(entries, (a, b) => jalaaliDateToComparable(b.date) - jalaaliDateToComparable(a.date));
  }

  bool get _hasMoreGroups => _currentIndex + _batchSize < _groups.length;

  void _loadMoreGroups() {
    if (_hasMoreGroups) setState(() => _currentIndex += _batchSize);
  }

  // the list's own conversion: by the wallet's currency (a contact has none → 0)
  num _convert(MainCurrency main, Object? amount, Object? fromCurrencyName) {
    final value = jsNumber(amount);
    if (!jsTruthy(value) || !jsTruthy(fromCurrencyName)) return 0;
    if (main.mainCurrency == null) return value;
    return main.convertToMainCurrency(value, fromCurrencyName);
  }

  num _balanceInMainCurrency(MainCurrency main, List<Map<String, dynamic>> transactions) {
    num balance = 0;
    for (final t in transactions) {
      final amount = _convert(main, t['amount'], (t['resource'] as Map?)?['currency']);
      if (t['type'] == 'income') balance += amount;
      if (t['type'] == 'expense') balance -= amount;
    }
    return balance;
  }

  // Group transactions by currency; toman and rial count as the main one
  // of the two, in its unit
  static List<CurrencyBalance> _currencyBalances(MainCurrency main, List<Map<String, dynamic>> transactions) {
    final groups = <String, ({num income, num expense})>{};
    for (final t in transactions) {
      final shown = main.toMainUnit(t['amount'], (t['resource'] as Map?)?['currency']);
      final currency = '${shown.currency}';
      final g = groups[currency] ?? (income: 0, expense: 0);
      final n = jsNumber(shown.amount);
      final amount = n.isNaN ? 0 : n;
      groups[currency] = (
        income: g.income + (t['type'] == 'income' ? amount : 0),
        expense: g.expense + (t['type'] == 'expense' ? amount : 0),
      );
    }
    final list = [
      for (final e in groups.entries)
        (currency: e.key, income: e.value.income, expense: e.value.expense, balance: e.value.income - e.value.expense),
    ];
    return jsSorted(list, (a, b) {
      if (b.expense != a.expense) return (b.expense - a.expense).sign.toInt();
      return (b.balance - a.balance).sign.toInt();
    });
  }

  Future<void> _showAllCurrencies(MainCurrency main, List<Map<String, dynamic>> transactions) =>
      showDayCurrenciesSheet(context, _currencyBalances(main, transactions));

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    final remaining = ref.watch(remainingBalanceProvider);
    final headerColor = paletteColor(widget.headerBackground) ?? p.primary;
    final visible = _groups.take(_currentIndex + _batchSize).toList();

    return ColoredBox(
      color: widget.backgroundColor ?? p.surfaceContainer,
      child: Column(
        children: [
          widget.header ?? _header(p, headerColor),
          Expanded(
            child: _groups.isEmpty
                ? Center(
                    child: Text('هیچ تراکنشی ندارید..',
                        style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20)),
                  )
                : ColoredBox(
                    color: widget.backgroundColor ?? p.surface,
                    child: ListView.separated(
                      key: const ValueKey('titled-transaction-list'),
                      padding: widget.contentPadding ?? EdgeInsets.symmetric(vertical: space(2)),
                      itemCount: visible.length + (_hasMoreGroups ? 1 : 0),
                      separatorBuilder: (_, _) => SizedBox(height: space(2)),
                      itemBuilder: (context, index) {
                        if (index == visible.length) {
                          // the sentinel came into view
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) _loadMoreGroups();
                          });
                          return const SizedBox(height: 1);
                        }
                        return _dayGroup(p, main, remaining, visible[index]);
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _header(PoolatoColors p, Color color) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      decoration: BoxDecoration(
        color: color,
        boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
      ),
      padding: EdgeInsets.fromLTRB(space(4), space(4) + top, space(4), space(4)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ?widget.corner,
              const Spacer(),
              Semantics(
                button: true,
                label: 'بازگشت',
                child: GestureDetector(
                  key: const ValueKey('titled-list-back'),
                  onTap: widget.onClose,
                  child: const BaseIcon('arrow-left', size: 32, color: Colors.white),
                ),
              ),
            ],
          ),
          SizedBox(height: space(2) + space(2)),
          Row(
            children: [
              ?widget.amount,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.left,
                      style: PoolatoTypography.titleMedium.copyWith(color: Colors.white),
                    ),
                    SizedBox(height: space(2)),
                    Text(widget.filter, style: PoolatoTypography.caption.copyWith(color: const Color(0xFFEAEAEA))),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dayGroup(PoolatoColors p, MainCurrency main, RemainingBalances remaining, _Group group) {
    final balance = _balanceInMainCurrency(main, group.transactions);
    final balanceColor = balance >= 0 ? p.success : p.error;
    const signStyle = TextStyle(fontWeight: FontWeight.w700);
    return Container(
      key: ValueKey('day-${group.date}'),
      padding: EdgeInsets.symmetric(vertical: space(2)),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(space(5), 0, space(5), space(2)),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border10))),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    getDayNameAndDateFromGregorian(group.date),
                    style: TextStyle(
                      fontFamily: kFontFamily,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: p.textOnMain10,
                    ),
                  ),
                ),
                Text.rich(
                  TextSpan(
                    style: TextStyle(fontFamily: kFontFamily, fontSize: 13, fontWeight: FontWeight.w600, color: balanceColor),
                    children: [
                      TextSpan(text: formatNumberWithCommas(jsNum(balance.abs()))),
                      if (balance < 0) const TextSpan(text: '-', style: signStyle),
                      if (balance > 0) const TextSpan(text: '+', style: signStyle),
                      TextSpan(text: ' ${main.mainCurrency?['name'] ?? ''}'),
                      if (_currencyBalances(main, group.transactions).length > 1)
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: GestureDetector(
                            key: ValueKey('day-details-${group.date}'),
                            onTap: () => _showAllCurrencies(main, group.transactions),
                            child: Text(
                              ' (جزییات)',
                              style: TextStyle(
                                fontFamily: kFontFamily,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: p.textOnMain30,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          for (final t in group.transactions)
            Container(
              padding: EdgeInsets.fromLTRB(space(5), space(1), space(5), 0),
              decoration: BoxDecoration(
                border: t == group.transactions.last ? null : Border(bottom: BorderSide(color: p.border10)),
              ),
              child: TransactionDetailed(
                key: ValueKey('transaction-${t['id']}'),
                type: '${t['type']}',
                category: _rec(t['category']),
                resource: _rec(t['resource']),
                currency: '${jsTruthy(t['currency']) ? t['currency'] : (t['resource'] as Map?)?['currency'] ?? ''}',
                description: '${t['description'] ?? ''}',
                amount: t['amount'],
                remainingResourceBalance: remaining.get(t['id']),
                destination: t['destination'] is Map ? _rec(t['destination']) : null,
                hasCommission: jsTruthy(t['hasCommission']),
                commissionAmount: t['commissionAmount'],
                onTap: () => showEditTransaction(context, {...t}),
              ),
            ),
        ],
      ),
    );
  }

  static Map<String, dynamic> _rec(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
}
