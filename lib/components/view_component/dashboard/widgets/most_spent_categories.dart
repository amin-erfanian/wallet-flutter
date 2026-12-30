// Port of components/view-component/dashboard/widgets/most-spent-categories.vue:
// the head categories with the most expense in the last 30 days (3). Tapping
// one opens its page with its transactions of the same 30 days.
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
import '../../../../views/transactions/category_view.dart' show openCategoryTransactions;
import '../../../common/base/base_icon.dart';
import '../../../shared/titled_transaction_list.dart' show paletteColor;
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
    final from = getPreviousMonthJalaali(today) ?? today;
    final categoryState = ref.watch(categoryProvider);
    final grouped = groupExpensesByHeadCategory(
      ref.watch(sortedTransactionListProvider),
      categoryState.categoryMap,
      from: from,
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
                    onTap: () => openCategoryTransactions(
                      context,
                      limited[i].category['id'],
                      type: 'expense',
                      from: from,
                      to: today,
                    ),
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
}
