// Port of views/transactions/category-view.vue: the transactions of a head
// category (or of a transfer one), or of one of its subcategories, picked in
// the sheet. Query: type ('expense' | 'income'), and from / to for other dates
// than the transactions page's filter (the dashboard's last 30 days).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_icon.dart';
import '../../components/common/base/base_return_header.dart';
import '../../components/shared/titled_transaction_list.dart';
import '../../components/view_component/transactions/subcategories_bottom_sheet.dart';
import '../../composables/use_category_transactions.dart';
import '../../composables/use_main_currency.dart';
import '../../constants/transfer_categories.dart';
import '../../layout/page_layout.dart';
import '../../router/config/route_names.dart';
import '../../stores/category/category_notifier.dart';
import '../../stores/filter/filter_notifier.dart';
import '../../stores/transaction/transaction_filter_getters.dart';
import '../../stores/transaction/transaction_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/get_formatted_date.dart';
import '../../utilities/js_values.dart';
import '../../utilities/transaction_balance_utilities.dart';

/// Opens a category's page over the current one.
void openCategoryTransactions(BuildContext context, Object? id, {required String type, String? from, String? to}) =>
    context.pushNamed(
      RouteNames.transactionsCategory,
      pathParameters: {'id': '$id'},
      queryParameters: {'type': type, 'from': ?from, 'to': ?to},
    );

class CategoryView extends ConsumerStatefulWidget {
  const CategoryView({super.key, required this.categoryId, required this.type, this.from, this.to});

  final String categoryId;

  /// 'expense' | 'income'
  final String type;
  final String? from;
  final String? to;

  @override
  ConsumerState<CategoryView> createState() => _CategoryViewState();
}

class _CategoryViewState extends ConsumerState<CategoryView> {
  Rec? _subCategory;

  late final Rec? _transferCategory = TRANSFER_CATEGORIES.where((c) => c['id'] == widget.categoryId).firstOrNull;

  bool get _hasRange => jsTruthy(widget.from) && jsTruthy(widget.to);

  List<Rec> _transactionsInScope() {
    if (!_hasRange) return ref.watch(filteredTransactionsProvider);
    final from = jalaaliDateKey(widget.from);
    final to = jalaaliDateKey(widget.to);
    return [
      for (final t in ref.watch(sortedTransactionListProvider))
        if (jalaaliDateKey(t['date']) >= from && jalaaliDateKey(t['date']) <= to) t,
    ];
  }

  // a transfer category has the contacts as its subcategories
  Rec _withContacts(Rec transferCategory, List<Rec> transactions) {
    final contacts = <Object?, Rec>{};
    for (final t in transactions) {
      final contact = getTransferContact(t);
      if (contact == null) continue;
      contacts[contact['id']] = {
        'id': contact['id'],
        'name': contact['name'],
        'icon': contact['icon'],
        'parentId': widget.categoryId,
      };
    }
    return {...transferCategory, 'isTransfer': true, 'subCategories': contacts.values.toList()};
  }

  Future<void> _pickSubCategory(Rec headCategory, List<Rec> transactions) async {
    final picked = await showSubcategoriesBottomSheet(context, headCategory: headCategory, transactions: transactions);
    if (picked == null || !mounted) return;
    // the sheet lists the head category too, to go back to all of it
    setState(() => _subCategory = jsTruthy(picked['parentId']) ? picked : null);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final main = ref.watch(mainCurrencyProvider);
    final categoryState = ref.watch(categoryProvider);
    final category = _transferCategory ??
        categoryState.allCategoriesTree.where((c) => '${c['id']}' == widget.categoryId).firstOrNull;

    num? amountOf(Rec t) => getAmountInCategory(t, categoryState.categoryMap,
        id: widget.categoryId, name: category?['name'], type: widget.type);
    final headTransactions =
        category == null ? const <Rec>[] : [for (final t in _transactionsInScope()) if (amountOf(t) != null) t];
    final headCategory =
        category != null && _transferCategory != null ? _withContacts(category, headTransactions) : category;

    final header = BaseReturnHeader(
      title: '${(_subCategory ?? headCategory)?['name'] ?? 'دسته‌بندی'}',
      returnPath: '/transactions',
    );
    if (headCategory == null) {
      return PageLayout(
        header: header,
        builder: (context, insets) => Padding(
          padding: EdgeInsets.symmetric(vertical: space(10), horizontal: space(4)) + insets,
          child: Text(
            'این دسته‌بندی پیدا نشد.',
            textAlign: TextAlign.center,
            style: PoolatoTypography.bodyMedium.copyWith(color: p.onSurfaceVariant),
          ),
        ),
      );
    }

    final shown = _subCategory == null
        ? headTransactions
        : [for (final t in headTransactions) if (isInSubCategory(t, _subCategory!['id'])) t];
    num total = 0;
    for (final t in shown) {
      total += main.convertToMainCurrency(amountOf(t) ?? 0, getTransactionCurrency(t));
    }
    final label = _transferCategory != null ? 'مجموع' : (widget.type == 'expense' ? 'کل هزینه' : 'کل درآمد');
    final date = ref.watch(filterProvider.select((s) => s.date));
    final from = _hasRange ? widget.from : date['from'];
    final to = _hasRange ? widget.to : date['to'];

    final summary = Padding(
      padding: EdgeInsets.fromLTRB(space(4), space(1), space(4), space(3)),
      child: Row(
        spacing: space(3),
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: space(1),
              children: [
                Text(
                  '$label: ${formatNumberWithCommas(jsNum(jsRound(total * 100) / 100))} ${main.mainCurrency?['name'] ?? ''}',
                  key: const ValueKey('category-total'),
                  style: PoolatoTypography.vLabelLarge.copyWith(color: p.onSurface),
                ),
                Text(
                  jsTruthy(from) && jsTruthy(to) ? '$from - $to' : '',
                  style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant),
                ),
              ],
            ),
          ),
          // there is nothing to pick for the commissions
          if (widget.categoryId != TRANSFER_FEE['id'])
            GestureDetector(
              key: const ValueKey('category-picker'),
              onTap: () => _pickSubCategory(headCategory, headTransactions),
              child: Container(
                padding: EdgeInsets.symmetric(vertical: space(2), horizontal: space(3)),
                decoration:
                    BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.pill)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: space(1.5),
                  children: [
                    Text(
                      _transferCategory != null ? 'انتخاب مخاطب' : 'انتخاب زیر مجموعه',
                      style: PoolatoTypography.vLabelMedium.copyWith(color: p.onSurface),
                    ),
                    BaseIcon('arrow-down', size: 16, color: p.onSurface),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    return PageLayout(
      header: header,
      builder: (context, insets) =>
          TitledTransactionList(transactions: shown, insets: insets, above: summary),
    );
  }
}

/// The `transactions-category` route.
Widget categoryViewFor(GoRouterState state) {
  final query = state.uri.queryParameters;
  return CategoryView(
    categoryId: state.pathParameters['id'] ?? '',
    type: query['type'] == 'income' ? 'income' : 'expense',
    from: query['from'],
    to: query['to'],
  );
}
