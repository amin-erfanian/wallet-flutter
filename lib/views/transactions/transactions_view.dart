// Port of views/transactions/transactions-view.vue (client 1.25.2).
// The header switches لیست / آمار (?displayType=, default آمار). Below it the
// period strip (tap: the filters sheet; status: the count, the red filter
// icon while filters hide some of the period's transactions) and the menu
// (filters, export, and search in the list).
// List: the filtered (and searched) transactions by day, newest first, five
// days at a time; each day with its balance in the main currency (transfers
// with contacts and commissions count) and a per-currency breakdown.
// Statistics: income / expense / remaining in the main currency (the bar
// chart above them collapses on tap), then the category doughnut (expense or
// income, tap a slice to show it in the middle) and the categories (swipe
// left to leave one out of the chart; tap to see its transactions).
//
// chart.js → fl_chart (not pixel identical). The doughnut's height (300px)
// stands in for the canvas size chart.js picked.
import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_expansion.dart';
import '../../components/common/base/base_icon.dart';
import '../../components/common/base/base_select.dart';
import '../../components/common/base/base_skeleton.dart';
import '../../components/common/base/base_text_input.dart';
import '../../components/general/options.dart';
import '../../components/general/swipe_action.dart';
import '../../components/shared/day_currencies_sheet.dart';
import '../../components/shared/titled_transaction_list.dart' show paletteColor;
import '../../components/view_component/dashboard/widgets/most_spent_categories.dart' show CategoryTransactionsPage;
import '../../components/view_component/transactions/edit_transaction/edit_transaction.dart';
import '../../components/view_component/transactions/filter/periodic_filter_component.dart';
import '../../components/view_component/transactions/filter/transaction_filters_component.dart';
import '../../components/view_component/transactions/transaction_detailed_component.dart';
import '../../composables/use_main_currency.dart';
import '../../stores/category/category_notifier.dart';
import '../../stores/filter/filter_notifier.dart';
import '../../stores/transaction/transaction_filter_getters.dart';
import '../../stores/transaction/transaction_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/get_formatted_date.dart';
import '../../utilities/is_premium_user_utilities.dart';
import '../../utilities/js_array.dart';
import '../../utilities/js_values.dart';
import 'exporter.dart';

typedef _Rec = Map<String, dynamic>;

const int _batchSize = 5;
const Color _fallbackCategoryColor = Color(0xFFFF6F61);

Map<String, dynamic> _rec(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

/// getPartyType: the stored side type, else a contact by its phone / shared
/// transactions.
String? transactionPartyType(_Rec transaction, String endpoint) {
  final stored = transaction['${endpoint}Type'];
  if (jsTruthy(stored)) return '$stored';
  final party = transaction[endpoint];
  if (party is! Map) return null;
  if (party['type'] == 'contact') return 'contact';
  return jsTruthy(party['phone']) || jsTruthy(party['sharedTransactionIds']) ? 'contact' : 'wallet';
}

/// How a transfer changes the money in the user's wallets (in the
/// transaction's currency): wallet → wallet moves nothing, contact → wallet
/// adds the amount, wallet → contact takes it away. A commission paid from a
/// wallet is always taken away.
num transferBalanceChange(_Rec transaction) {
  final sourceType = transactionPartyType(transaction, 'resource') ?? 'wallet';
  final destinationType = transactionPartyType(transaction, 'destination') ?? 'wallet';
  final amountValue = jsNumber(transaction['amount']);
  final amount = amountValue.isNaN ? 0 : amountValue;
  num change = 0;
  if (sourceType == 'contact' && destinationType == 'wallet') change = amount;
  if (sourceType == 'wallet' && destinationType == 'contact') change = -amount;
  if (sourceType == 'wallet' && jsTruthy(transaction['hasCommission'])) {
    final commission = jsNumber(removeCommas(transaction['commissionAmount']));
    change -= commission.isNaN ? 0 : commission;
  }
  return change;
}

Object? transactionCurrency(_Rec transaction) {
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
List<CurrencyBalance> currencyBalancesOf(List<_Rec> transactions, [MainCurrency? main]) {
  num shownAmount(Object? amount, Object? storedCurrency) {
    final n = main == null ? jsNumber(amount) : jsNumber(main.toMainUnit(amount, storedCurrency).amount);
    return n.isNaN ? 0 : n;
  }

  final income = <String, num>{};
  final expense = <String, num>{};
  final order = <String>[];
  for (final t in transactions) {
    final storedCurrency = transactionCurrency(t);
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
      final change = shownAmount(transferBalanceChange(t), storedCurrency);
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

/// A category of the statistics (groupedTransactionsBy{Expense,Income}Category).
class StatCategory {
  StatCategory({required this.key, required this.category});

  /// the category's name (the JS map's key)
  final String key;
  final _Rec category;
  final List<_Rec> transactions = [];

  /// in the main currency (named expense for both types, like the JS)
  num expense = 0;
}

/// Groups the filtered transactions of [type] by head category name, in the
/// main currency, most first.
List<StatCategory> groupByCategory(
  List<_Rec> filtered,
  String type,
  Map<String, _Rec> categoryMap,
  MainCurrency main,
) {
  final groups = <String, StatCategory>{};
  for (final t in filtered) {
    if (t['type'] != type) continue;
    final category = _rec(t['category']);
    final currency = transactionCurrency(t);
    final parentId = category['parentId'];
    final head = jsTruthy(parentId) ? (categoryMap['$parentId'] ?? category) : category;
    final name = '${head['name']}';
    final group = groups.putIfAbsent(
      name,
      () => StatCategory(key: name, category: {
        'id': head['id'],
        'name': head['name'],
        'color': head['color'],
        'icon': head['icon'],
        'parentId': jsTruthy(parentId) ? null : category['parentId'],
      }),
    );
    group.transactions.add(t);
    group.expense += main.convertToMainCurrency(jsNumber(t['amount']), currency);
  }
  return jsSorted(groups.values, (a, b) => (b.expense - a.expense).sign.toInt());
}

class TransactionsView extends ConsumerStatefulWidget {
  const TransactionsView({super.key, this.initialDisplayType});

  /// ?displayType=list | statistics
  final String? initialDisplayType;

  @override
  ConsumerState<TransactionsView> createState() => _TransactionsViewState();
}

class _TransactionsViewState extends ConsumerState<TransactionsView> {
  late String _displayType = widget.initialDisplayType ?? 'statistics';

  bool _showSearch = false;
  final TextEditingController _search = TextEditingController();
  String _searchQuery = '';
  String _debouncedSearchQuery = '';
  Timer? _searchDebounce;

  int _currentIndex = 0;
  List<_Rec>? _lastFiltered;

  bool _isTotalChartExpanded = true;
  String _categoryChartType = 'expense';
  final Set<String> _hiddenCategories = {};
  String? _clickedCategoryKey;
  Object? _groupingIdentity;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final filterStore = ref.read(filterProvider.notifier);
      filterStore.initializePeriodContextsIfNeeded();
      filterStore.ensureDates();
      // checkFilterType: free users only have the monthly period
      filterStore.resetToMonthlyIfNeeded(await isPremiumUser());
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _setDisplayType(String type) {
    setState(() => _displayType = type);
    if (type == 'statistics') _removeSearch();
  }

  void _removeSearch() {
    _searchDebounce?.cancel();
    _search.clear();
    setState(() {
      _showSearch = false;
      _searchQuery = '';
      _debouncedSearchQuery = '';
      _currentIndex = 0;
    });
  }

  void _handleSearchInput(String query) {
    setState(() => _searchQuery = query);
    _searchDebounce?.cancel();
    if (query.trim().isEmpty) {
      setState(() {
        _debouncedSearchQuery = '';
        _currentIndex = 0;
      });
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      // a stale value (typed or cleared again since) is ignored
      if (!mounted || query != _searchQuery) return;
      setState(() {
        _debouncedSearchQuery = query;
        _currentIndex = 0;
      });
    });
  }

  void _handleMenuAction(String key, List<_Rec> listSearched) {
    if (key == 'filter') showTransactionFilters(context);
    if (key == 'export') {
      showExporter(context, transactions: listSearched, dateRange: ref.read(filterProvider).date);
    }
    if (key == 'search') setState(() => _showSearch = !_showSearch);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final filterState = ref.watch(filterProvider);
    final filtered = ref.watch(filteredTransactionsProvider);
    final transactionList = ref.watch(transactionProvider.select((s) => s.transactionList));

    // the lastSalaryTransaction watcher of the filters sheet
    ref.listen(lastSalaryTransactionProvider, (_, salary) {
      Future.microtask(() {
        if (mounted) ref.read(filterProvider.notifier).lastSalaryChanged(salary?['date']);
      });
    }, fireImmediately: true);
    // a changed filter starts the list over (resetPagination)
    if (!identical(filtered, _lastFiltered)) {
      _lastFiltered = filtered;
      _currentIndex = 0;
    }

    // transactionsInCurrentDateScope
    final date = filterState.date;
    final scopeCount = !jsTruthy(date['from'])
        ? 0
        : filterState.periodType['key'] == 'fromStart'
            ? transactionList.length
            : filterTransactionsByDateOnly(transactionList, date).length;
    final hasFiltersActivated = filtered.length < scopeCount;

    final query = _debouncedSearchQuery.trim().toLowerCase();
    final listSearched = query.isEmpty
        ? filtered
        : [for (final t in filtered) if ('${t['description'] ?? ''}'.toLowerCase().contains(query)) t];

    final menuOptions = [
      const OptionItem(key: 'filter', text: 'فیلترها', icon: 'filter.outline'),
      const OptionItem(key: 'export', text: 'خروجی لیست تراکنش‌ها', icon: 'export'),
      if (_displayType != 'statistics') const OptionItem(key: 'search', text: 'جستجو', icon: 'search'),
    ];

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          _header(p),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(space(2), space(4), space(2), 0),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: PeriodicFilter(
                                    filter: filterState.filter,
                                    store: ref.read(filterProvider.notifier),
                                    onOpenOtherFilters: () => showTransactionFilters(context),
                                    status: _filterStatus(p, listSearched.length, hasFiltersActivated),
                                  ),
                                ),
                                SizedBox(width: space(2)),
                                Center(
                                  child: Options(
                                    options: menuOptions,
                                    onOptionClick: (key) => _handleMenuAction(key, listSearched),
                                  ),
                                ),
                              ],
                            ),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOut,
                              child: _showSearch ? _searchBox(p) : const SizedBox(width: double.infinity),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_displayType == 'list')
                      ..._listSlivers(p, listSearched)
                    else
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(space(2), space(2), space(2), space(4)),
                        sliver: SliverToBoxAdapter(child: _statistics(p, filtered, filterState)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(PoolatoColors p) {
    Widget display(String type, String label) => Expanded(
          child: GestureDetector(
            key: ValueKey('display-$type'),
            onTap: () => _setDisplayType(type),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
              padding: EdgeInsets.all(space(2)),
              decoration: BoxDecoration(
                color: _displayType == type ? const Color(0x40FFFFFF) : null,
                borderRadius: BorderRadius.circular(space(3)),
              ),
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: PoolatoTypography.bodyMedium.copyWith(color: const Color(0xFFFAFAFA))),
            ),
          ),
        );

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: p.primary,
        boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
      ),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kMaxWidth),
        child: Padding(
          padding: EdgeInsets.fromLTRB(space(2), space(8), space(2), space(4)),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: space(12)),
            child: Row(children: [display('list', 'لیست'), SizedBox(width: space(4)), display('statistics', 'آمار')]),
          ),
        ),
      ),
    );
  }

  Widget _filterStatus(PoolatoColors p, int count, bool hasFiltersActivated) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$count تراکنش',
              key: const ValueKey('transactions-count'),
              style: TextStyle(fontFamily: kFontFamily, fontSize: 10, color: p.textOnMain30)),
          if (hasFiltersActivated) ...[
            SizedBox(width: space(1)),
            SizedBox(
              key: const ValueKey('filters-active'),
              width: 12,
              height: 12,
              child: OverflowBox(maxWidth: 16, maxHeight: 16, child: BaseIcon('filter.outline', size: 16, color: p.error)),
            ),
          ],
        ],
      );

  Widget _searchBox(PoolatoColors p) => Padding(
        padding: EdgeInsets.only(top: space(3)),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border.all(color: p.border10),
            borderRadius: BorderRadius.circular(space(4)),
          ),
          child: BaseTextInput(
            value: _searchQuery,
            onChanged: _handleSearchInput,
            placeholder: 'جستجو',
            prependIcon: 'search',
            append: GestureDetector(
              key: const ValueKey('search-close'),
              onTap: _removeSearch,
              child: BaseIcon('close-circle', size: 22, color: p.textOnMain30),
            ),
          ),
        ),
      );

  // ---------- list ----------

  List<Widget> _listSlivers(PoolatoColors p, List<_Rec> listSearched) {
    final isFetching = ref.watch(transactionProvider.select((s) => s.isLoading));
    final groups = groupTransactionsByDate(listSearched);
    final visible = groups.take(_currentIndex + _batchSize).toList();
    final hasMoreGroups = _currentIndex + _batchSize < groups.length;
    final padding = EdgeInsets.fromLTRB(space(2), space(2), space(2), space(4));

    if (isFetching && visible.isEmpty) {
      return [
        SliverPadding(
          padding: padding,
          sliver: SliverList.separated(
            itemCount: 5,
            separatorBuilder: (_, _) => SizedBox(height: space(2)),
            itemBuilder: (_, _) => const BaseSkeleton(fullWidth: true, height: 130),
          ),
        ),
      ];
    }
    if (visible.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Text('تراکنشی وجود ندارد',
                style: PoolatoTypography.titleSmall.copyWith(color: p.textOnMain40)),
          ),
        ),
      ];
    }
    final main = ref.watch(mainCurrencyProvider);
    final remaining = ref.watch(remainingBalanceProvider);
    return [
      SliverPadding(
        padding: padding,
        sliver: SliverList.separated(
          itemCount: visible.length + (hasMoreGroups ? 1 : 0),
          separatorBuilder: (_, _) => SizedBox(height: space(2)),
          itemBuilder: (context, index) {
            if (index == visible.length) {
              // the sentinel came into view
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _currentIndex + _batchSize < groups.length) {
                  setState(() => _currentIndex += _batchSize);
                }
              });
              return const SizedBox(height: 1);
            }
            return _dayGroup(p, main, remaining, visible[index]);
          },
        ),
      ),
    ];
  }

  // getBalanceInMainCurrency
  num _balanceInMainCurrency(MainCurrency main, List<_Rec> transactions) {
    num balance = 0;
    for (final t in transactions) {
      final currency = transactionCurrency(t);
      if (t['type'] == 'transfer') {
        balance += main.convertToMainCurrency(transferBalanceChange(t), currency);
        continue;
      }
      final amount = main.convertToMainCurrency(jsNumber(t['amount']), currency);
      if (t['type'] == 'income') balance += amount;
      if (t['type'] == 'expense') balance -= amount;
    }
    return balance;
  }

  Widget _dayGroup(PoolatoColors p, MainCurrency main, RemainingBalances remaining, DayGroup group) {
    final balance = _balanceInMainCurrency(main, group.transactions);
    final balanceColor = balance >= 0 ? p.success : p.error;
    final balanceStyle = TextStyle(fontFamily: kFontFamily, fontSize: 13, fontWeight: FontWeight.w600, color: balanceColor);
    final hasManyCurrencies = currencyBalancesOf(group.transactions, main).length > 1;
    return Container(
      key: ValueKey('day-${group.date}'),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(3))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(6)),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border10))),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    getDayNameAndDateFromGregorian(group.date),
                    style: TextStyle(fontFamily: kFontFamily, fontSize: 14, fontWeight: FontWeight.w600, color: p.textOnMain20),
                  ),
                ),
                Text(formatNumberWithCommas(balance.abs()), style: balanceStyle),
                const SizedBox(width: 2),
                if (balance < 0)
                  Text('-', style: balanceStyle.copyWith(fontWeight: FontWeight.w700, color: p.error)),
                if (balance > 0)
                  Text('+', style: balanceStyle.copyWith(fontWeight: FontWeight.w700, color: p.success)),
                const SizedBox(width: 2),
                Text('${main.mainCurrency?['name'] ?? ''}', style: balanceStyle),
                if (hasManyCurrencies) ...[
                  const SizedBox(width: 2),
                  GestureDetector(
                    key: ValueKey('day-details-${group.date}'),
                    onTap: () => showDayCurrenciesSheet(context, currencyBalancesOf(group.transactions, main)),
                    child: Text(
                      '(جزییات)',
                      style: TextStyle(
                        fontFamily: kFontFamily,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: p.textOnMain30,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: space(5)),
            child: Column(
              children: [
                for (final t in group.transactions)
                  TransactionDetailed(
                    key: ValueKey('transaction-${t['id']}'),
                    type: '${t['type']}',
                    category: _rec(t['category']),
                    resource: _rec(t['resource']),
                    currency: '${jsTruthy(t['currency']) ? t['currency'] : (t['resource'] as Map?)?['currency'] ?? ''}',
                    description: '${t['description'] ?? ''}',
                    amount: t['amount'],
                    remainingResourceBalance: remaining.get(t['id']),
                    remainingDestinationBalance: remaining.getDestination(t['id']),
                    destination: t['destination'] is Map ? _rec(t['destination']) : null,
                    hasCommission: jsTruthy(t['hasCommission']),
                    commissionAmount: t['commissionAmount'],
                    onTap: () => showEditTransaction(context, {...t}),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- statistics ----------

  num _sumInMain(MainCurrency main, List<_Rec> transactions) {
    num sum = 0;
    for (final t in transactions) {
      sum += main.convertToMainCurrency(jsNumber(t['amount']), transactionCurrency(t));
    }
    return sum;
  }

  Color _categoryColor(_Rec category, Map<String, _Rec> categoryMap) {
    var name = category['color'];
    if (name == 'inherit' && jsTruthy(category['parentId'])) name = categoryMap['${category['parentId']}']?['color'];
    return paletteColor(name) ?? _fallbackCategoryColor;
  }

  Widget _statistics(PoolatoColors p, List<_Rec> filtered, FilterState filterState) {
    final main = ref.watch(mainCurrencyProvider);
    final mainName = '${main.mainCurrency?['name'] ?? ''}';
    final report = ref.watch(transactionTotalReportProvider);
    final categoryState = ref.watch(categoryProvider);
    final categoryMap = categoryState.categoryMap;

    // Transfers with a contact (and commissions) move money in or out of the
    // wallets, so they count as income/expense like in the day totals
    final transferChanges = [
      for (final t in report['transfer']?.transactions ?? const <_Rec>[])
        main.convertToMainCurrency(transferBalanceChange(t), transactionCurrency(t)),
    ];
    final totalIncome = _sumInMain(main, report['income']?.transactions ?? const []) +
        transferChanges.where((c) => c > 0).fold<num>(0, (s, c) => s + c);
    final totalExpense = _sumInMain(main, report['expense']?.transactions ?? const []) -
        transferChanges.where((c) => c < 0).fold<num>(0, (s, c) => s + c);
    final leftBalance = totalIncome - totalExpense;
    String expression(num v) => jsTruthy(v) ? formatNumberWithCommas(jsRound(v)) : '0';

    final categories = groupByCategory(filtered, _categoryChartType, categoryMap, main);
    // the shown categories start over when the grouping changes (the Vue map
    // was replaced, every showInChart back to true)
    final identity = (_categoryChartType, filtered);
    if (_groupingIdentity != identity) {
      _groupingIdentity = identity;
      _hiddenCategories.clear();
      _clickedCategoryKey = null;
    }
    final shown = [for (final c in categories) if (!_hiddenCategories.contains(c.key)) c];
    final totalSelected = shown.fold<num>(0, (s, c) => s + _sumInMain(main, c.transactions));
    String percentOf(StatCategory c) => (_sumInMain(main, c.transactions) / totalSelected * 100).toStringAsFixed(2);
    StatCategory? clicked;
    for (final c in shown) {
      if (c.key == _clickedCategoryKey) clicked = c;
    }
    clicked ??= shown.isEmpty ? null : shown.first;

    final amountsStyle = PoolatoTypography.bodySmall.copyWith(color: p.textOnMain20);
    final expressionStyle = amountsStyle.copyWith(color: p.textOnMain40);

    Widget amount(String key, String value, String label, {Widget? sign}) => Expanded(
          child: Column(
            children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: '$value '),
                  if (sign != null) WidgetSpan(alignment: PlaceholderAlignment.middle, child: sign),
                  TextSpan(text: mainName),
                ]),
                key: ValueKey('total-$key'),
                textAlign: TextAlign.center,
                style: amountsStyle,
              ),
              Text(label, textAlign: TextAlign.center, style: expressionStyle),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(5)),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
          child: BaseExpansion(
            expanded: _isTotalChartExpanded,
            onChanged: (v) => setState(() => _isTotalChartExpanded = v),
            contentAbove: GestureDetector(
              onTap: () => setState(() => _isTotalChartExpanded = false),
              child: Padding(
                padding: EdgeInsets.only(top: space(1)),
                child: SizedBox(height: 90, child: _totalChart(p, leftBalance, totalExpense, totalIncome)),
              ),
            ),
            header: Padding(
              padding: EdgeInsets.symmetric(vertical: space(2)),
              child: Row(
                children: [
                  amount('income', expression(totalIncome), 'درآمد'),
                  amount('expense', expression(totalExpense), 'هزینه'),
                  amount(
                    'left',
                    formatNumberWithCommas(leftBalance.abs()),
                    'باقیمانده',
                    sign: leftBalance == 0
                        ? null
                        : Text(leftBalance > 0 ? '+ ' : '- ',
                            style: amountsStyle.copyWith(color: leftBalance > 0 ? p.success : p.error)),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: space(2)),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.all(space(2)),
                child: SizedBox(
                  height: 300,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(child: _doughnut(p, shown, categoryMap, totalSelected)),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 200),
                        child: categories.isEmpty
                            ? Text('تراکنشی وجود ندارد', style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10))
                            : clicked == null
                                ? const SizedBox.shrink()
                                : _chartData(p, clicked, categoryMap, main, mainName, percentOf(clicked)),
                      ),
                      PositionedDirectional(
                        start: 0,
                        top: space(1),
                        child: Container(
                          decoration: BoxDecoration(color: p.border10, borderRadius: BorderRadius.circular(space(2))),
                          child: SizedBox(
                            width: 110,
                            child: BaseSelect<String>(
                              key: const ValueKey('category-chart-type'),
                              options: const [
                                BaseSelectOption(name: 'هزینه‌ها', value: 'expense'),
                                BaseSelectOption(name: 'درآمدها', value: 'income'),
                              ],
                              value: _categoryChartType == 'expense'
                                  ? const BaseSelectOption(name: 'هزینه‌ها', value: 'expense')
                                  : const BaseSelectOption(name: 'درآمدها', value: 'income'),
                              textStyle: PoolatoTypography.bodySmall,
                              onChanged: (o) => setState(() => _categoryChartType = o.value),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              for (var i = 0; i < categories.length; i++)
                _categoryRow(p, categories[i], categoryMap, mainName, totalSelected, filterState,
                    last: i == categories.length - 1),
            ],
          ),
        ),
      ],
    );
  }

  Widget _totalChart(PoolatoColors p, num left, num expense, num income) {
    const colors = [Color(0xFFBA68C8), Color(0xFFFF6F61), Color(0xFF4DB6AC)];
    final values = [
      left > 0 ? jsRound(left).toDouble() : 0.0,
      jsTruthy(jsRound(expense)) ? jsRound(expense).toDouble() : 0.0,
      jsTruthy(jsRound(income)) ? jsRound(income).toDouble() : 0.0,
    ];
    final maxY = values.reduce((a, b) => a > b ? a : b);
    return Directionality(
      // chart.js draws left to right whatever the page's direction
      textDirection: TextDirection.ltr,
      child: BarChart(
        BarChartData(
          maxY: maxY <= 0 ? 1 : maxY,
          alignment: BarChartAlignment.spaceAround,
          barTouchData: BarTouchData(enabled: false),
          titlesData: FlTitlesData(show: false),
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(color: p.border10, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: true, border: Border(bottom: BorderSide(color: p.border10))),
          barGroups: [
            for (var i = 0; i < 3; i++)
              BarChartGroupData(x: i, barRods: [
                BarChartRodData(
                  toY: values[i],
                  width: 55,
                  color: colors[i],
                  borderRadius: BorderRadius.circular(20),
                ),
              ]),
          ],
        ),
        duration: const Duration(milliseconds: 500),
      ),
    );
  }

  Widget _doughnut(PoolatoColors p, List<StatCategory> shown, Map<String, _Rec> categoryMap, num totalSelected) {
    final border = p.surfaceContainer;
    return LayoutBuilder(builder: (context, constraints) {
      final radius = constraints.biggest.shortestSide / 2;
      // cutout 80%
      final thickness = radius * 0.2;
      final sections = shown.isEmpty
          ? [
              for (var i = 0; i < 5; i++)
                PieChartSectionData(
                  value: 0.2,
                  color: const Color(0xFFB3B3B3),
                  radius: thickness,
                  showTitle: false,
                  borderSide: BorderSide(color: border, width: 3),
                ),
            ]
          : [
              for (final c in shown)
                PieChartSectionData(
                  value: double.parse((_sumInMain(ref.read(mainCurrencyProvider), c.transactions) / totalSelected * 100)
                      .toStringAsFixed(2)),
                  color: _categoryColor(c.category, categoryMap),
                  radius: thickness,
                  showTitle: false,
                  borderSide: BorderSide(color: border, width: 3),
                ),
            ];
      return PieChart(
        PieChartData(
          sections: sections,
          centerSpaceRadius: radius - thickness,
          sectionsSpace: 0,
          startDegreeOffset: -90,
          pieTouchData: PieTouchData(
            enabled: shown.isNotEmpty,
            touchCallback: (event, response) {
              if (event is! FlTapUpEvent) return;
              final index = response?.touchedSection?.touchedSectionIndex ?? -1;
              if (index < 0 || index >= shown.length) return;
              setState(() => _clickedCategoryKey = shown[index].key);
            },
          ),
        ),
      );
    });
  }

  Widget _chartData(
    PoolatoColors p,
    StatCategory clicked,
    Map<String, _Rec> categoryMap,
    MainCurrency main,
    String mainName,
    String percent,
  ) {
    return Column(
      key: const ValueKey('chart-data'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: _categoryColor(clicked.category, categoryMap)),
          child: BaseIcon('${clicked.category['icon']}', key: ValueKey(clicked.category['icon']), size: 32, color: p.textOnMinor10),
        ),
        SizedBox(height: space(1)),
        Padding(
          padding: EdgeInsets.only(bottom: space(1)),
          child: Text(clicked.key,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: PoolatoTypography.bodyLarge.copyWith(color: p.textOnMain10)),
        ),
        SizedBox(height: space(1)),
        Text(
          '${formatNumberWithCommas(jsRound(_sumInMain(main, clicked.transactions)))} $mainName',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: PoolatoTypography.labelLarge.copyWith(color: p.textOnMain10),
        ),
        SizedBox(height: space(1)),
        Text('$percent%', style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain40)),
      ],
    );
  }

  Widget _categoryRow(
    PoolatoColors p,
    StatCategory category,
    Map<String, _Rec> categoryMap,
    String mainName,
    num totalSelected,
    FilterState filterState, {
    required bool last,
  }) {
    final showInChart = !_hiddenCategories.contains(category.key);
    return SwipeAction(
      key: ValueKey('stat-category-${category.key}'),
      rightDirection: false,
      leftActionBackground: const Color(0xFFEAEAEA),
      onSwipeLeft: () => setState(() {
        if (!_hiddenCategories.remove(category.key)) _hiddenCategories.add(category.key);
      }),
      rightAction: BaseIcon(showInChart ? 'eye-slash' : 'eye', color: p.textOnMain10),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _showCategoryTransactions(category, filterState),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(5)),
          decoration: BoxDecoration(
            color: p.surfaceContainer,
            border: last ? null : Border(bottom: BorderSide(color: p.border10)),
          ),
          child: Stack(
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: showInChart ? _categoryColor(category.category, categoryMap) : p.disabled,
                    ),
                    child: BaseIcon('${category.category['icon']}', size: 18, color: p.textOnMinor10),
                  ),
                  SizedBox(width: space(2)),
                  Expanded(
                    child: Text(category.key,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
                  ),
                  SizedBox(width: space(2)),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: '${formatNumberWithCommas(category.expense)} $mainName '),
                      TextSpan(
                        text: showInChart ? '(${(category.expense / totalSelected * 100).toStringAsFixed(2)}%)' : '( - )',
                        style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain40),
                      ),
                    ]),
                    softWrap: false,
                    style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
                  ),
                ],
              ),
              if (!showInChart)
                Positioned.fill(child: ColoredBox(color: p['background'].withValues(alpha: 0.4))),
            ],
          ),
        ),
      ),
    );
  }

  void _showCategoryTransactions(StatCategory category, FilterState filterState) {
    final main = ref.read(mainCurrencyProvider);
    final mainName = '${main.mainCurrency?['name'] ?? ''}';
    _Rec? head;
    for (final c in ref.read(categoryProvider).allCategoriesTree) {
      if (c['id'] == category.category['id']) head = c;
    }
    final isExpense = _categoryChartType == 'expense';
    final date = filterState.date;
    Navigator.of(context).push(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 400),
      reverseTransitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (_, _, _) => CategoryTransactionsPage(
        headCategory: head ?? category.category,
        transactions: category.transactions,
        periodText: '${date['from']} - ${date['to']}',
        totalTextOf: (showing, transactions) {
          Object? currency;
          num sum = 0;
          for (final t in transactions) {
            currency = transactionCurrency(t);
            sum += jsNumber(t['amount']);
          }
          final isSub = jsTruthy(showing['parentId']);
          if (isSub && !(sum > 0)) return '';
          return '${isExpense ? 'کل هزینه' : 'کل درآمد'}: '
              '${formatNumberWithCommas(main.convertToMainCurrency(sum, currency))} $mainName';
        },
      ),
      transitionsBuilder: (_, animation, _, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero)
            .animate(CurvedAnimation(parent: animation, curve: const Cubic(0.54, 0.35, 0.29, 0.99))),
        child: child,
      ),
    ));
  }
}

/// transactionsInCurrentDateScope (not fromStart): every transaction in the
/// filter's dates, whatever the other filters.
List<_Rec> filterTransactionsByDateOnly(List<_Rec> transactions, Map<String, dynamic> date) {
  int? comparable(Object? v) {
    try {
      return jalaaliDateToComparable('$v');
    } catch (_) {
      return null;
    }
  }

  final from = comparable(date['from']);
  final to = comparable(date['to']);
  if (from == null || to == null) return const [];
  return [
    for (final t in transactions)
      if (() {
        final at = comparable(t['date']);
        return at != null && at >= from && at <= to;
      }())
        t,
  ];
}

/// The `transactions` route: ?displayType= picks the first view.
Widget transactionsViewFor(GoRouterState state) =>
    TransactionsView(initialDisplayType: state.uri.queryParameters['displayType']);
