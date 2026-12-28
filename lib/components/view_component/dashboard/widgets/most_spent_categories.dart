// Port of components/view-component/dashboard/widgets/most-spent-categories.vue:
// the head categories with the most expense in the last 30 days (3). Tapping
// one slides in its transactions; the title there opens the subcategories
// sheet to narrow them to one sub category.
// Vue quirks kept: a category's expense adds amounts of every currency, shown
// with its first transaction's currency.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../composables/use_main_currency.dart';
import '../../../../stores/category/category_notifier.dart';
import '../../../../stores/transaction/transaction_notifier.dart';
import '../../../../theme/poolato_colors.dart';
import '../../../../theme/typography.dart';
import '../../../../utilities/data_convertor_utilities.dart';
import '../../../../utilities/get_formatted_date.dart';
import '../../../../utilities/jalaali_calculations.dart';
import '../../../../utilities/js_array.dart';
import '../../../../utilities/js_values.dart';
import '../../../../utilities/transaction_balance_utilities.dart';
import '../../../common/base/base_icon.dart';
import '../../../shared/titled_transaction_list.dart';
import '../../transactions/subcategories_bottom_sheet.dart';
import 'widget_card.dart';

/// A head category with its expense transactions of the period.
typedef SpentCategory = ({Rec category, List<Rec> transactions, num expense, Object? currency});

/// groupedTransactionsByExpenseCategory: by head category, most spent first.
/// The list is sorted newest first, so only the last 30 days are walked.
({Map<Object?, SpentCategory> map, List<SpentCategory> sorted}) groupExpensesByHeadCategory(
  List<Rec> sortedTransactions,
  Map<String, Rec> categoryMap, {
  required String from,
  required String to,
  MainCurrency? main,
}) {
  // toman and rial are summed in the main unit of the two
  final shown = _ShownUnits(main);
  final fromKey = jalaaliDateKey(from);
  final toKey = jalaaliDateKey(to);
  final map = <Object?, SpentCategory>{};
  for (final transaction in sortedTransactions) {
    final date = jalaaliDateKey(transaction['date']);
    if (date < fromKey) break;
    if (date > toKey || transaction['type'] != 'expense') continue;
    final category = Map<String, dynamic>.from(transaction['category'] as Map? ?? const {});
    final parentId = category['parentId'];
    final parent = (parentId != null && parentId != '') ? (categoryMap['$parentId'] ?? category) : category;
    final saved = map[parent['id']] ??
        (category: parent, transactions: <Rec>[], expense: 0, currency: shown.unitOf(transaction));
    saved.transactions.add(transaction);
    map[parent['id']] = (
      category: saved.category,
      transactions: saved.transactions,
      expense: jsNum(saved.expense + shown.amountOf(transaction)),
      currency: saved.currency,
    );
  }
  for (final e in map.entries.toList()) {
    final g = e.value;
    map[e.key] = (
      category: g.category,
      transactions: g.transactions,
      expense: jsNum(jsRound(g.expense * 100) / 100),
      currency: g.currency,
    );
  }
  final sorted = jsSorted(map.values, (a, b) => (b.expense - a.expense).sign.toInt());
  return (map: map, sorted: sorted);
}

/// The unit a transaction is shown and summed in (the main one of toman and
/// rial), and its amount in it; without [main] as stored.
class _ShownUnits {
  const _ShownUnits(this.main);
  final MainCurrency? main;

  Object? _storedUnit(Rec t) => jsTruthy(t['currency']) ? t['currency'] : (t['resource'] as Map?)?['currency'];

  Object? unitOf(Rec t) {
    if (main == null) return (t['resource'] as Map?)?['currency'];
    return main!.shownUnitOf(_storedUnit(t));
  }

  num amountOf(Rec t) {
    if (main == null) return jsNumber(t['amount']);
    return main!.mainUnitAmount(t['amount'], _storedUnit(t));
  }
}

class MostSpentCategoriesWidget extends ConsumerWidget {
  const MostSpentCategoriesWidget({super.key, this.size = 3, this.onOpenActions});

  final int size;
  final ValueChanged<String>? onOpenActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final today = getCurrentJalaaliDateTime();
    final categoryState = ref.watch(categoryProvider);
    final grouped = groupExpensesByHeadCategory(
      ref.watch(sortedTransactionListProvider),
      categoryState.categoryMap,
      from: getPreviousMonthJalaali(today) ?? today,
      to: today,
      main: ref.watch(mainCurrencyProvider),
    );
    final limited = grouped.sorted.take(size).toList();

    Color categoryColor(Rec category) {
      var name = category['color'];
      if (name == 'inherit' && category['parentId'] != null) {
        name = categoryState.categoryMap['${category['parentId']}']?['color'];
      }
      return paletteColor(name) ?? const Color(0xFFFF6F61);
    }

    return WidgetCard(
      widgetKey: 'most-spent-categories',
      routeLabel: 'مشاهده بیشتر..',
      routeName: 'transactions',
      onOpenActions: onOpenActions,
      titleWidget: Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'پر هزینه‌ترین‌ها '),
          TextSpan(
            text: '(30 روز گذشته)',
            style: TextStyle(fontSize: 12, letterSpacing: -0.8, color: p.textOnMain30),
          ),
        ]),
        style: TextStyle(fontFamily: kFontFamily, fontSize: 16, color: p.textOnMain10),
      ),
      child: limited.isEmpty
          ? const WidgetNoContent(icon: 'chart', text: 'در 30 روز گذشته تراکنشی ثبت نکردید!')
          : Column(
              children: [
                for (var i = 0; i < limited.length; i++)
                  GestureDetector(
                    key: ValueKey('most-spent-${limited[i].category['id']}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _showCategoryTransactions(context, ref, limited[i]),
                    child: Container(
                      padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
                      decoration: BoxDecoration(
                        border: i < limited.length - 1 ? Border(bottom: BorderSide(color: p.border10)) : null,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: categoryColor(limited[i].category)),
                            child: BaseIcon('${limited[i].category['icon']}', size: 18, color: p.textOnMinor10),
                          ),
                          SizedBox(width: space(2)),
                          Expanded(
                            child: Text(
                              '${limited[i].category['name']}',
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
                            ),
                          ),
                          SizedBox(width: space(2)),
                          Text(
                            '${formatNumberWithCommas(limited[i].expense)} ${limited[i].currency ?? ''}',
                            softWrap: false,
                            style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  void _showCategoryTransactions(BuildContext context, WidgetRef ref, SpentCategory spent) {
    final tree = ref.read(categoryProvider).allCategoriesTree;
    Rec? head;
    for (final c in tree) {
      if (c['id'] == spent.category['id']) head = c;
    }
    Navigator.of(context).push(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 400),
      reverseTransitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (_, _, _) => CategoryTransactionsPage(
        headCategory: head ?? spent.category,
        transactions: spent.transactions,
      ),
      transitionsBuilder: (_, animation, _, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero)
            .animate(CurvedAnimation(parent: animation, curve: const Cubic(0.54, 0.35, 0.29, 0.99))),
        child: child,
      ),
    ));
  }
}

/// The head category's transactions of the period, or one sub category's
/// (picked in the subcategories sheet from the title). Used by the most-spent
/// widget and the transactions page's statistics.
class CategoryTransactionsPage extends ConsumerStatefulWidget {
  const CategoryTransactionsPage({
    super.key,
    required this.headCategory,
    required this.transactions,
    this.periodText = '30 روز گذشته',
    this.canOpenSubCategories = true,
    this.totalTextOf,
  });

  final Rec headCategory;

  /// the head category's transactions
  final List<Rec> transactions;

  /// the period under the total (the transactions page: the filter's dates)
  final String periodText;

  final bool canOpenSubCategories;

  /// The total line for the shown category and its transactions; the most
  /// spent widget's (کل هزینه in the transactions' currency) by default.
  final String Function(Rec showingCategory, List<Rec> transactions)? totalTextOf;

  @override
  ConsumerState<CategoryTransactionsPage> createState() => _CategoryTransactionsPageState();
}

class _CategoryTransactionsPageState extends ConsumerState<CategoryTransactionsPage> {
  late Rec _showingCategory = widget.headCategory;

  bool get _isSub => _showingCategory['parentId'] != null && _showingCategory['parentId'] != '';

  // a contact is what a transfer category has instead of subcategories
  static bool _isInSubCategory(Rec t, Object? subId) {
    final sub = t['type'] == 'transfer' ? getTransferContact(t) : t['category'] as Map?;
    return sub?['id'] == subId;
  }

  List<Rec> get _showingTransactions => _isSub
      ? [for (final t in widget.transactions) if (_isInSubCategory(t, _showingCategory['id'])) t]
      : widget.transactions;

  String get _categoryTotalExpense {
    if (widget.totalTextOf != null) return widget.totalTextOf!(_showingCategory, _showingTransactions);
    final shown = _ShownUnits(ref.watch(mainCurrencyProvider));
    Object? currency;
    num sum = 0;
    for (final t in _showingTransactions) {
      currency = shown.unitOf(t);
      sum += shown.amountOf(t);
    }
    if (_isSub && !(sum > 0)) return '';
    return 'کل هزینه: ${formatNumberWithCommas(jsNum(jsRound(sum * 100) / 100))} $currency';
  }

  Future<void> _openSubCategories() async {
    final picked = await showSubcategoriesBottomSheet(
      context,
      headCategory: widget.headCategory,
      transactions: widget.transactions,
    );
    if (picked != null && mounted) setState(() => _showingCategory = picked);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const white = Color(0xFFFFFFFF);
    return Material(
      child: TitledTransactionList(
        transactions: _showingTransactions,
        title: '${_showingCategory['name']}',
        filter: '',
        onClose: () => Navigator.of(context).pop(),
        header: Container(
          width: double.infinity,
          padding: EdgeInsets.all(space(4)),
          decoration: BoxDecoration(
            color: p.primary,
            boxShadow: [BoxShadow(color: p['background-shadow'], offset: const Offset(0, 2), blurRadius: 4)],
          ),
          child: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      key: const ValueKey('most-spent-subcategories'),
                      onTap: widget.canOpenSubCategories ? _openSubCategories : null,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.canOpenSubCategories) ...[
                            const RotatedBox(quarterTurns: 1, child: BaseIcon('arrow-right', size: 18, color: white)),
                            SizedBox(width: space(2)),
                          ],
                          Text('${_showingCategory['name']}', style: PoolatoTypography.bodyLarge.copyWith(color: white)),
                        ],
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: const BaseIcon('close-circle', size: 26, color: white),
                    ),
                  ],
                ),
                SizedBox(height: space(2)),
                DefaultTextStyle(
                  style: PoolatoTypography.caption.copyWith(color: const Color(0xFFEAEAEA)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_categoryTotalExpense, key: const ValueKey('most-spent-total')),
                      Text(widget.periodText),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
