// Port of views/budget/budget-view.vue (client 2.0): the budget page.
// Header: add and the menu (sort by spent share or by hand, budget
// settings). A summary card (the month's total in the most budgeted
// currency, spent and remaining or over; (سایر ارزها) per currency), the
// month strip, the budgets (swipe right: edit, left: delete; the arrow opens
// a note; the dots: edit / delete; dragged by the handle in custom order),
// an add card, and, without budgets, copying last month's.
// A budget's icon or name opens its own page (route budget-detail).
// Toman and rial budgets count as the main one of the two, in its unit. The
// summary's numbers count to the new ones, and a month change slides the old
// month's budgets out the way the month moved and the new ones in.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../components/common/base/base_bottom_sheet.dart';
import '../../components/common/base/base_button.dart';
import '../../components/common/base/base_expansion.dart';
import '../../components/common/base/base_header_button.dart';
import '../../components/common/base/base_icon.dart';
import '../../components/common/base/base_return_header.dart';
import '../../components/common/base/base_text_input.dart';
import '../../components/general/action_bottom_sheet.dart';
import '../../components/general/confirmation_modal.dart';
import '../../components/general/options.dart';
import '../../components/general/progress.dart';
import '../../components/general/swipe_action.dart';
import '../../components/view_component/budget/add_budget.dart';
import '../../components/view_component/budget/budget_settings_component.dart';
import '../../components/view_component/budget/edit_budget_amount.dart';
import '../../components/view_component/transactions/filter/periodic_filter_component.dart';
import '../../composables/use_main_currency.dart';
import '../../composables/use_tweened_number.dart';
import '../../constants/budget_sort.dart';
import '../../router/config/route_names.dart';
import '../../stores/budget_filter/budget_filter_notifier.dart';
import '../../stores/budgets/budget_notifier.dart';
import '../../stores/category/category_notifier.dart';
import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';
import '../../utilities/compare_jalaali_date_utilities.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/js_values.dart';

typedef _Rec = Map<String, dynamic>;

num _amountOf(Object? v) {
  final n = jsNumber(removeCommas(v));
  return n.isNaN ? 0 : n;
}

/// budgetProgress: spent / amount, in percent.
double budgetProgress(_Rec budget) {
  final progress = _amountOf(budget['spent']) / _amountOf(budget['amount']) * 100;
  return progress.isNaN ? 0 : progress.toDouble();
}

/// An amount of [budget] in the main one of toman and rial (inMainUnit).
num budgetInMainUnit(Object? amount, _Rec budget, MainCurrency main) =>
    main.mainUnitAmount(_amountOf(amount), budget['currency']);

/// budgetSpendExpression: "1,000 از 5,000 تومان"; with [main], in the main
/// one of toman and rial.
String budgetSpendExpression(_Rec budget, [MainCurrency? main]) {
  if (main == null) return '${budget['spent']} از ${budget['amount']} ${budget['currency']}';
  return '${formatNumberWithCommas(jsNum(budgetInMainUnit(budget['spent'], budget, main)))} از '
      '${formatNumberWithCommas(jsNum(budgetInMainUnit(budget['amount'], budget, main)))} '
      '${main.mainUnitOf(budget['currency']) ?? ''}';
}

/// getCategoryColor: a sub category's inherited colour is its parent's.
String budgetCategoryColor(Map? category, Map<String, _Rec> categoryMap) {
  if (category?['color'] == 'inherit' && jsTruthy(category?['parentId'])) {
    return '${categoryMap['${category!['parentId']}']?['color'] ?? 'primary'}';
  }
  return '${category?['color'] ?? 'primary'}';
}

/// The month's budgets per currency, the largest total first
/// (totalMonthBudget); with [main], toman and rial budgets count as the main
/// one of the two, in its unit.
List<({String currency, num totalAmount, List<_Rec> budgets})> budgetTotalsByCurrency(List<_Rec> budgets,
    [MainCurrency? main]) {
  final groups = <String, List<_Rec>>{};
  for (final budget in budgets) {
    final currency = main == null ? budget['currency'] : main.mainUnitOf(budget['currency']);
    groups.putIfAbsent(jsTruthy(currency) ? '$currency' : 'unknown', () => []).add(budget);
  }
  num amountOf(_Rec b) => main == null ? _amountOf(b['amount']) : budgetInMainUnit(b['amount'], b, main);
  final list = [
    for (final e in groups.entries)
      (currency: e.key, totalAmount: e.value.fold<num>(0, (s, b) => s + amountOf(b)), budgets: e.value),
  ];
  final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])]
    ..sort((a, b) {
      final d = b.$2.totalAmount - a.$2.totalAmount;
      return d != 0 ? d.sign.toInt() : a.$1 - b.$1;
    });
  return [for (final e in indexed) e.$2];
}

class BudgetView extends ConsumerStatefulWidget {
  const BudgetView({super.key});

  @override
  ConsumerState<BudgetView> createState() => _BudgetViewState();
}

class _BudgetViewState extends ConsumerState<BudgetView> with SingleTickerProviderStateMixin {
  static const int _reorderAnimationMs = 500;

  final Set<Object?> _expanded = {};
  final Map<Object?, Timer> _descriptionTimers = {};

  /// The dragged order, shown until the store has the new indexes.
  List<_Rec>? _draggedList;

  bool get _isReorderActive => ref.read(budgetProvider).sortMode == BUDGET_SORT_MODES['CUSTOM'];
  late bool _showDragHandle = _isReorderActive;
  Timer? _dragHandleTimer;

  // FLIP: each card's offset from its old place, animated to zero
  final Map<Object?, GlobalKey> _cardKeys = {};
  Map<Object?, double> _flipOffsets = {};
  late final AnimationController _flip =
      AnimationController(vsync: this, duration: const Duration(milliseconds: _reorderAnimationMs));

  @override
  void initState() {
    super.initState();
    // Initialize budget filter contexts on mount
    Future.microtask(() {
      if (mounted) ref.read(budgetFilterProvider.notifier).initializePeriodContexts();
    });
  }

  @override
  void dispose() {
    _dragHandleTimer?.cancel();
    for (final timer in _descriptionTimers.values) {
      timer.cancel();
    }
    _flip.dispose();
    super.dispose();
  }

  GlobalKey _cardKey(Object? id) => _cardKeys.putIfAbsent(id, GlobalKey.new);

  double? _topOf(Object? id) {
    final box = _cardKeys[id]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return null;
    return box.localToGlobal(Offset.zero).dy;
  }

  void _animateReorder(VoidCallback reorder) {
    final oldTops = {for (final id in _cardKeys.keys) id: _topOf(id)};
    reorder();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final offsets = <Object?, double>{};
      for (final id in _cardKeys.keys) {
        final oldTop = oldTops[id];
        final newTop = _topOf(id);
        if (oldTop == null || newTop == null || oldTop == newTop) continue;
        offsets[id] = oldTop - newTop;
      }
      if (offsets.isEmpty) return;
      setState(() => _flipOffsets = offsets);
      _flip.forward(from: 0);
    });
  }

  Future<void> _handleMenuAction(String key) async {
    if (key == 'settings') {
      final periodType = await showBudgetSettings(context, filter: ref.read(budgetFilterProvider).budgetFilter);
      if (periodType != null) ref.read(budgetFilterProvider.notifier).setPeriodType(periodType);
      return;
    }
    if (!BUDGET_SORT_MODES.values.contains(key)) return;
    if (key == ref.read(budgetProvider).sortMode) return;
    _animateReorder(() => ref.read(budgetProvider.notifier).setSortMode(key));
    final active = key == BUDGET_SORT_MODES['CUSTOM'];
    _dragHandleTimer?.cancel();
    _dragHandleTimer = Timer(const Duration(milliseconds: _reorderAnimationMs), () {
      if (mounted) setState(() => _showDragHandle = active);
    });
  }

  // Saves the dragged order as the budgets' indexes (synced to the server);
  // if it can't be saved, the list goes back to the saved order
  Future<void> _updateOrder(List<_Rec> list, int oldIndex, int newIndex) async {
    final reordered = [...list];
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    setState(() => _draggedList = reordered);
    try {
      await ref.read(budgetProvider.notifier).reorderBudgets(reordered);
    } catch (_) {
      // the saved order comes back
    } finally {
      if (mounted) setState(() => _draggedList = null);
    }
  }

  void _performDescriptionInput(_Rec budget, String value) {
    _descriptionTimers[budget['id']]?.cancel();
    _descriptionTimers[budget['id']] = Timer(const Duration(milliseconds: 700), () {
      ref.read(budgetProvider.notifier).updateBudget({...budget, 'description': value}, updateStore: false).catchError((_) {});
    });
  }

  Future<void> _handleDeleteBudget(_Rec budget) async {
    await showConfirmationModal(
      context,
      variant: ConfirmationVariant.danger,
      title: 'آیا نسبت به حذف بودجه "${(budget['category'] as Map?)?['name']}" اطمینان دارین؟',
      confirmText: 'حذف کن!',
      cancelText: 'نه! بیخیال',
      onConfirm: () => ref.read(budgetProvider.notifier).deleteBudget(budget),
    );
  }

  Future<void> _handleAlterBottomSheet(_Rec budget) async {
    final action = await showAlterBottomAction(context, title: 'عملیات');
    if (!mounted) return;
    if (action == 'edit') showEditBudgetAmount(context, budget: {...budget});
    if (action == 'delete') _handleDeleteBudget(budget);
  }

  // a budget's own page: what it's made of, and its transactions
  void _showCategoryTransactions(_Rec budget) =>
      context.pushNamed(RouteNames.budgetDetail, pathParameters: {'id': '${budget['id']}'});

  // ------------------------------------------------------------ month changes
  // the shown month's budgets are one block, swapped as the month changes;
  // 1 when a later month comes in, -1 for an earlier one
  String _monthKey = '';
  int _monthDirection = 1;

  void _trackMonth(Object? from) {
    final next = '${from ?? ''}';
    if (next != _monthKey) {
      if (next.isNotEmpty && _monthKey.isNotEmpty) {
        try {
          _monthDirection = compareJalaaliDates(next, _monthKey) >= 0 ? 1 : -1;
        } catch (_) {}
      }
      _monthKey = next;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final filterState = ref.watch(budgetFilterProvider);
    final sortMode = ref.watch(budgetProvider.select((s) => s.sortMode));
    final isReorderActive = sortMode == BUDGET_SORT_MODES['CUSTOM'];
    final categoryMap = ref.watch(categoryProvider.select((s) => s.categoryMap));

    // showStoreBudgets: the month's budgets lying inside the filter's dates
    final filterDate = filterState.date;
    bool inside(_Rec budget) {
      final date = budget['date'] as Map?;
      if (!jsTruthy(date?['from']) || !jsTruthy(filterDate['from']) || !jsTruthy(date?['to']) || !jsTruthy(filterDate['to'])) {
        return false;
      }
      try {
        return compareJalaaliDates('${date!['from']}', '${filterDate['from']}') >= 0 &&
            compareJalaaliDates('${date['to']}', '${filterDate['to']}') <= 0;
      } catch (_) {
        return false;
      }
    }

    final main = ref.watch(mainCurrencyProvider);
    _trackMonth(filterDate['from']);
    final currentMonthBudgets = _draggedList ?? [for (final b in ref.watch(currentMonthBudgetsProvider)) if (inside(b)) b];
    final totals = budgetTotalsByCurrency(currentMonthBudgets, main);
    final most = totals.isEmpty ? null : totals.first;
    num spentFor(String currency) => currentMonthBudgets
        .where((b) => '${main.mainUnitOf(b['currency'])}' == currency)
        .fold<num>(0, (s, b) => s + budgetInMainUnit(b['spent'], b, main));
    num remainingFor(String currency) {
      num total = 0;
      for (final g in totals) {
        if (g.currency == currency) total = g.totalAmount;
      }
      return total - spentFor(currency);
    }

    String? sortIcon(String mode) => sortMode == mode ? 'tick' : null;
    final menuOptions = [
      OptionItem(key: 'sort', text: 'مرتب‌سازی', icon: 'sort', children: [
        OptionItem(key: BUDGET_SORT_MODES['SPENT']!, text: 'بر اساس درصد خرج', icon: sortIcon(BUDGET_SORT_MODES['SPENT']!)),
        OptionItem(key: BUDGET_SORT_MODES['CUSTOM']!, text: 'دستی', icon: sortIcon(BUDGET_SORT_MODES['CUSTOM']!)),
      ]),
      const OptionItem(key: 'settings', text: 'تنظیمات بودجه', icon: 'settings'),
    ];

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          BaseReturnHeader(
            title: 'بودجه‌بندی',
            returnPath: '/tools',
            appendCorner: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                BaseHeaderButton(
                  key: const ValueKey('budget-header-add'),
                  icon: 'add',
                  label: 'افزودن بودجه',
                  onPressed: () => showAddBudget(context, period: filterDate),
                ),
                SizedBox(width: space(3)),
                // matches the round header buttons
                Options(
                  size: 40,
                  iconSize: 20,
                  triggerColor: p.surfaceContainer,
                  iconColor: p.onSurface,
                  hasShadow: true,
                  options: menuOptions,
                  onOptionClick: _handleMenuAction,
                ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxWidth),
                child: ListView(
                  padding: EdgeInsets.all(space(4)),
                  children: [
                    _summary(p, most, totals, spentFor, remainingFor),
                    SizedBox(height: space(4)),
                    PeriodicFilter(
                      filter: filterState.budgetFilter,
                      store: ref.read(budgetFilterProvider.notifier),
                      hasShadow: false,
                    ),
                    SizedBox(height: space(4)),
                    // a month's budgets as one block: the old month's slide out the
                    // way the month moved, the new month's come in after
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 380),
                      reverseDuration: const Duration(milliseconds: 200),
                      switchInCurve: const Cubic(0.2, 0.8, 0.3, 1),
                      switchOutCurve: Curves.easeIn,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.topCenter,
                        children: [...previous, ?current],
                      ),
                      transitionBuilder: (child, animation) {
                        final isIncoming = child.key == ValueKey('budget-month-$_monthKey');
                        final dx = isIncoming ? -32.0 * _monthDirection : 28.0 * _monthDirection;
                        return FadeTransition(
                          opacity: animation,
                          child: AnimatedBuilder(
                            animation: animation,
                            builder: (_, inner) =>
                                Transform.translate(offset: Offset(dx * (1 - animation.value), 0), child: inner),
                            child: child,
                          ),
                        );
                      },
                      child: Column(
                        key: ValueKey('budget-month-$_monthKey'),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                    AnimatedBuilder(
                      animation: _flip,
                      builder: (context, _) => ReorderableListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: EdgeInsets.zero,
                        buildDefaultDragHandles: false,
                        itemCount: currentMonthBudgets.length,
                        onReorderItem: (oldIndex, newIndex) => _updateOrder(currentMonthBudgets, oldIndex, newIndex),
                        proxyDecorator: (child, index, animation) =>
                            Transform.scale(scale: 1.02, child: Material(type: MaterialType.transparency, child: child)),
                        itemBuilder: (context, index) {
                          final budget = currentMonthBudgets[index];
                          final id = budget['id'];
                          final offset = (_flipOffsets[id] ?? 0) * (1 - Curves.ease.transform(_flip.value));
                          return Padding(
                            key: ValueKey(id),
                            padding: EdgeInsets.only(bottom: space(4)),
                            child: Transform.translate(
                              offset: Offset(0, _flip.isAnimating ? offset : 0),
                              child: KeyedSubtree(
                                key: _cardKey(id),
                                child: _budgetCard(p, budget, index, categoryMap, isReorderActive, main),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    _addCard(p, filterDate),
                    if (currentMonthBudgets.isEmpty) _noContent(p),
                        ],
                      ),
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

  Widget _summary(
    PoolatoColors p,
    ({String currency, num totalAmount, List<_Rec> budgets})? most,
    List<({String currency, num totalAmount, List<_Rec> budgets})> totals,
    num Function(String) spentFor,
    num Function(String) remainingFor,
  ) {
    final currency = most?.currency;
    final spent = currency == null ? 0 : spentFor(currency);
    final remaining = currency == null ? 0 : remainingFor(currency);
    final tiles = [
      (key: 'spent', title: 'خرج‌شده', amount: spent, dot: p['warning']),
      remaining < 0
          ? (key: 'over', title: 'بیش از بودجه', amount: -remaining, dot: p.error)
          : (key: 'remaining', title: 'باقی‌مانده', amount: remaining, dot: p.success),
    ];

    return Container(
      padding: EdgeInsets.all(space(4)),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('کل بودجه‌ی این ماه', style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant)),
                        SizedBox(width: space(1)),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          child: totals.length > 1
                              ? GestureDetector(
                                  key: const ValueKey('budget-other-currencies'),
                                  onTap: () => _showAllCurrencies(totals, spentFor, remainingFor),
                                  child: Text(
                                    '(سایر ارزها)',
                                    style: PoolatoTypography.vBodySmall.copyWith(
                                      color: p.primary,
                                      decoration: TextDecoration.underline,
                                      decorationColor: p.primary,
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                    SizedBox(height: space(1)),
                    Row(
                      children: [
                        Flexible(
                          child: TweenedNumber(
                            value: most?.totalAmount ?? 0,
                            builder: (_, total) {
                              final totalText = formatNumberWithCommas(jsNum(total));
                              return Text(totalText.isEmpty ? '0' : totalText,
                                  key: const ValueKey('budget-total'),
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface));
                            },
                          ),
                        ),
                        SizedBox(width: space(1)),
                        Text(currency ?? '', style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant)),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(width: space(2)),
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: p['info-container']),
                child: BaseIcon('budget', size: 24, color: p['on-info-container']),
              ),
            ],
          ),
          SizedBox(height: space(3.5)),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // the second tile keeps its place, its key only changes its colours
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) SizedBox(width: space(2)),
                Expanded(
                  child: Container(
                    key: ValueKey('budget-tile-${tiles[i].key}'),
                    padding: EdgeInsets.symmetric(vertical: space(2.5), horizontal: space(3)),
                    decoration: BoxDecoration(color: p.surfaceContainerLowest, borderRadius: BorderRadius.circular(space(3))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: tiles[i].dot)),
                            SizedBox(width: space(1.5)),
                            Text(tiles[i].title, style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
                          ],
                        ),
                        SizedBox(height: space(0.5)),
                        // a long amount wraps its currency below it
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.end,
                          spacing: space(2),
                          children: [
                            TweenedNumber(
                              key: ValueKey('budget-tile-amount-$i'),
                              value: tiles[i].amount,
                              builder: (_, amount) => Text(formatNumberWithCommas(jsNum(amount)),
                                  style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface)),
                            ),
                            Text(currency ?? '',
                                style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showAllCurrencies(
    List<({String currency, num totalAmount, List<_Rec> budgets})> totals,
    num Function(String) spentFor,
    num Function(String) remainingFor,
  ) {
    return showPoolatoSheet<void>(
      context,
      title: 'بودجه تمام ارزها',
      builder: (sheetContext) {
        final p = sheetContext.palette;
        final small = PoolatoTypography.bodySmall;
        return Padding(
          padding: EdgeInsets.all(space(4)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < totals.length; i++)
                Container(
                  padding: EdgeInsets.symmetric(vertical: space(3)),
                  decoration: BoxDecoration(
                    border: i < totals.length - 1 ? Border(bottom: BorderSide(color: p.border10)) : null,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(totals[i].currency,
                                style: PoolatoTypography.bodyLarge.copyWith(fontWeight: FontWeight.w600, color: p.textOnMain10)),
                            SizedBox(height: space(1)),
                            Text('بودجه: ${formatNumberWithCommas(totals[i].totalAmount)}', style: small.copyWith(color: p.primary)),
                            SizedBox(height: space(0.5)),
                            Text('خرج شده: ${formatNumberWithCommas(spentFor(totals[i].currency))}',
                                style: small.copyWith(color: p.error)),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('باقیمانده',
                              style: small.copyWith(fontWeight: FontWeight.w500, color: p.textOnMain20)),
                          const SizedBox(height: 2),
                          () {
                            final remaining = remainingFor(totals[i].currency);
                            final color = remaining >= 0 ? p.success : p.error;
                            return Text(
                              '${formatNumberWithCommas(remaining.abs())}${remaining < 0 ? '-' : remaining > 0 ? '+' : ''}',
                              style: PoolatoTypography.bodyLarge.copyWith(fontWeight: FontWeight.w600, color: color),
                            );
                          }(),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _budgetCard(
      PoolatoColors p, _Rec budget, int index, Map<String, _Rec> categoryMap, bool isReorderActive, MainCurrency main) {
    final id = budget['id'];
    final expanded = _expanded.contains(id);
    final category = budget['category'] as Map? ?? const {};
    const handleDuration = Duration(milliseconds: 250);
    final parentName = jsTruthy(category['parentId']) ? '${categoryMap['${category['parentId']}']?['name'] ?? ''}' : '';

    final header = Container(
      padding: EdgeInsets.all(space(4)),
      color: p.surfaceContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // collapsed, so showing/hiding it slides the content
              AnimatedContainer(
                duration: handleDuration,
                width: _showDragHandle ? 22 + space(2) : 0,
                child: AnimatedOpacity(
                  duration: handleDuration,
                  opacity: _showDragHandle ? 1 : 0,
                  child: UnconstrainedBox(
                    constrainedAxis: Axis.vertical,
                    alignment: AlignmentDirectional.centerStart,
                    clipBehavior: Clip.hardEdge,
                    child: ReorderableDragStartListener(
                      index: index,
                      enabled: isReorderActive && _showDragHandle,
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(end: space(2)),
                        child: BaseIcon('drag', size: 22, color: p.textOnMain30),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    if (jsTruthy(category['icon'])) ...[
                      GestureDetector(
                        onTap: () => _showCategoryTransactions(budget),
                        child: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: p.icon(budgetCategoryColor(category, categoryMap)),
                          ),
                          child: BaseIcon('${category['icon']}', size: 20, color: p.textOnMinor10),
                        ),
                      ),
                      SizedBox(width: space(2)),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GestureDetector(
                            key: ValueKey('budget-title-$id'),
                            onTap: () => _showCategoryTransactions(budget),
                            child: Text.rich(
                              TextSpan(children: [
                                TextSpan(text: '${category['name'] ?? ''} '),
                                TextSpan(
                                  text: parentName.isNotEmpty ? ' ($parentName)' : '',
                                  style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30),
                                ),
                              ]),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10),
                            ),
                          ),
                          Text(
                            budgetSpendExpression(budget, main),
                            key: ValueKey('budget-spend-$id'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain40),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                key: ValueKey('budget-arrow-$id'),
                onTap: () => setState(() => expanded ? _expanded.remove(id) : _expanded.add(id)),
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: p['background'], borderRadius: BorderRadius.circular(space(2))),
                  child: AnimatedRotation(
                    // rotate(90deg), open: rotate(-90deg)
                    turns: expanded ? -0.25 : 0.25,
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.ease,
                    child: BaseIcon('arrow-right', size: 16, color: p.textOnMain10),
                  ),
                ),
              ),
              GestureDetector(
                key: ValueKey('budget-dots-$id'),
                onTap: () => _handleAlterBottomSheet(budget),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: Transform.translate(
                    offset: const Offset(-5, 0),
                    child: RotatedBox(quarterTurns: 1, child: BaseIcon('dots', size: 20, color: p.textOnMain30)),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: space(4)),
          ProgressBar(colorChange: true, percentage: budgetProgress(budget)),
        ],
      ),
    );

    return SwipeAction(
      key: ValueKey('budget-$id'),
      borderRadius: BorderRadius.circular(space(2)),
      leftDirection: !expanded,
      rightDirection: !expanded,
      onSwipeLeft: () => _handleDeleteBudget(budget),
      onSwipeRight: () => showEditBudgetAmount(context, budget: {...budget}),
      leftAction: const Text('ویرایش'),
      rightAction: const Text('حذف'),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(space(2)),
        child: BaseExpansion(
          header: header,
          expanded: expanded,
          defaultExpansion: false,
          onChanged: (v) => setState(() => v ? _expanded.add(id) : _expanded.remove(id)),
          contentBelow: Container(
            padding: EdgeInsets.all(space(4)),
            decoration: BoxDecoration(color: p.surfaceContainer, border: Border(top: BorderSide(color: p.border10))),
            child: BaseTextInput(
              value: '${budget['description'] ?? ''}',
              onChanged: (v) => _performDescriptionInput(budget, v),
              placeholder: 'افزودن یادداشت...',
              textStyle: PoolatoTypography.bodySmall.copyWith(color: p.textOnMain30),
            ),
          ),
        ),
      ),
    );
  }

  Widget _addCard(PoolatoColors p, Map<String, dynamic> period) => GestureDetector(
        key: const ValueKey('budget-add-card'),
        onTap: () => showAddBudget(context, period: period),
        child: Container(
          padding: EdgeInsets.all(space(4)),
          decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(2))),
          child: Row(
            children: [
              Expanded(
                child: Text('افزودن بودجه جدید', style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain10)),
              ),
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p['background'], borderRadius: BorderRadius.circular(space(2))),
                child: BaseIcon('add', size: 20, color: p.textOnMain10),
              ),
            ],
          ),
        ),
      );

  Widget _noContent(PoolatoColors p) {
    final style = PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20);
    return Padding(
      padding: EdgeInsets.only(top: space(4)),
      child: Column(
        children: [
          Text('هنوز بودجه‌ای برای این بازه ماهانه ثبت نکردی!', textAlign: TextAlign.center, style: style),
          SizedBox(height: space(1)),
          Text('برای راحتی کار میتونی بودجه ماه قبلت رو کپی کنی', textAlign: TextAlign.center, style: style),
          Padding(
            padding: EdgeInsets.symmetric(vertical: space(4), horizontal: space(6)),
            child: SizedBox(
              width: 160 - space(12),
              child: BaseButton(
                key: const ValueKey('budget-copy'),
                size: ButtonSize.medium,
                isBlock: true,
                onPressed: () => ref.read(budgetProvider.notifier).copyPreviousMonthBudgets().catchError((_) {}),
                child: const Text('کپی کن'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
