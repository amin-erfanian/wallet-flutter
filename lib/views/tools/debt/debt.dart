// Port of views/tools/debt/debt.vue (route debt): the debts page. A summary
// (what people owe the user and what the user owes, each in the main
// currency plus the other currencies; the net, approximate with foreign
// balances, and a link to the rates), tabs (all, claims, debts), then the
// people with balances in sections: open, and the settled ones folded away.
// Each card: the face, name, next settlement due date and a pill per
// currency. The sort menu (by hand: dragged by the handle, by amount, by
// due date) and export. A card opens the person's page.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_header_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/common/base/base_tab_switcher.dart';
import '../../../components/general/options.dart';
import '../../../composables/use_main_currency.dart';
import '../../../constants/debt_sort.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/contacts/contacts_notifier.dart';
import '../../../stores/debt/debt_notifier.dart';
import '../../../stores/transaction/transaction_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/contact_balances.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';
import 'add_debt/add_debts_view.dart';
import 'exporter.dart';

const int _maxSafe = 9007199254740991;

/// What the debts page shows of a contact.
class DebtPageModel {
  DebtPageModel({
    required this.contacts,
    required this.groupedDebts,
    required this.transactions,
    required this.main,
  });

  final List<Rec> contacts;
  final Map<Object?, DebtGroup> groupedDebts;
  final List<Rec> transactions;
  final MainCurrency main;

  late final Map<Object?, num> totals = {
    for (final c in contacts) c['id']: contactTotalInMain(c, groupedDebts, main),
  };

  late final Map<Object?, int> _transactionCounts = () {
    final counts = <Object?, int>{};
    for (final t in transactions) {
      final ids = {(t['resource'] as Map?)?['id'], (t['destination'] as Map?)?['id']};
      for (final id in ids) {
        if (id != null) counts[id] = (counts[id] ?? 0) + 1;
      }
    }
    return counts;
  }();

  int itemCount(Object? id) => (groupedDebts[id]?.debts.length ?? 0) + (_transactionCounts[id] ?? 0);

  bool hasDebtData(Object? id) => itemCount(id) > 0 || (totals[id] ?? 0) != 0;

  List<ConsolidatedBalance> balancesOf(Rec contact) => contactConsolidatedBalances(contact, groupedDebts, main);

  bool isSettled(Rec contact) => balancesOf(contact).isEmpty;

  bool matchesFilter(Rec contact, String type) {
    if (!hasDebtData(contact['id'])) return false;
    final total = totals[contact['id']] ?? 0;
    if (type == 'debt') return total < 0;
    if (type == 'claim') return total > 0;
    return true;
  }

  List<Rec> get debtContacts => [for (final c in contacts) if (hasDebtData(c['id'])) c];
}

num _debtIndexOf(Rec contact) => contact['debtIndex'] is num ? contact['debtIndex'] as num : _maxSafe;

int _sign(num v) => v > 0 ? 1 : (v < 0 ? -1 : 0);

/// The people in [sortMode]'s order (stable, like the JS sort).
List<Rec> orderDebtContacts(List<Rec> contacts, String sortMode, DebtPageModel model) {
  int byCustomOrder(Rec a, Rec b) => _sign(_debtIndexOf(a) - _debtIndexOf(b));
  num sizeOf(Rec c) => (model.totals[c['id']] ?? 0).abs();
  num dueDaysOf(Rec c) => nextDueOf(c)?.days ?? double.infinity;
  int byNearestDue(Rec a, Rec b) {
    final da = dueDaysOf(a), db = dueDaysOf(b);
    if (da == db) return byCustomOrder(a, b);
    return _sign(da - db);
  }

  final compare = switch (sortMode) {
    'amount' => (Rec a, Rec b) => _sign(sizeOf(b) - sizeOf(a)),
    'amount-asc' => (Rec a, Rec b) => _sign(sizeOf(a) - sizeOf(b)),
    'due' => byNearestDue,
    _ => byCustomOrder,
  };
  final indexed = [for (var i = 0; i < contacts.length; i++) (i, contacts[i])]
    ..sort((a, b) {
      final c = compare(a.$2, b.$2);
      return c != 0 ? c : a.$1 - b.$1;
    });
  return [for (final e in indexed) e.$2];
}

class DebtView extends ConsumerStatefulWidget {
  const DebtView({super.key});

  @override
  ConsumerState<DebtView> createState() => _DebtViewState();
}

class _DebtViewState extends ConsumerState<DebtView> with SingleTickerProviderStateMixin {
  static const int _reorderAnimationMs = 500;

  String _filterType = 'all';
  // the settled people are folded away until asked for
  bool _showSettled = false;
  Map<String, List<Rec>>? _draggedSections;

  late bool _showDragHandle = ref.read(debtProvider).sortMode == DEBT_SORT_MODES['CUSTOM'];
  Timer? _dragHandleTimer;

  final Map<Object?, GlobalKey> _cardKeys = {};
  Map<Object?, double> _flipOffsets = {};
  late final AnimationController _flip =
      AnimationController(vsync: this, duration: const Duration(milliseconds: _reorderAnimationMs));

  @override
  void dispose() {
    _dragHandleTimer?.cancel();
    _flip.dispose();
    super.dispose();
  }

  GlobalKey _cardKey(Object? id) => _cardKeys.putIfAbsent(id, GlobalKey.new);

  double? _topOf(Object? id) {
    final box = _cardKeys[id]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return null;
    return box.localToGlobal(Offset.zero).dy;
  }

  // Slides the people from their old places to the new ones (FLIP)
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

  void _handleMenuAction(String key) {
    if (key == 'export') {
      showDebtExporter(context);
      return;
    }
    if (!DEBT_SORT_MODES.values.contains(key)) return;
    if (key == ref.read(debtProvider).sortMode) return;
    _animateReorder(() => ref.read(debtProvider.notifier).setSortMode(key));
    final active = key == DEBT_SORT_MODES['CUSTOM'];
    _dragHandleTimer?.cancel();
    _dragHandleTimer = Timer(const Duration(milliseconds: _reorderAnimationMs), () {
      if (mounted) setState(() => _showDragHandle = active);
    });
  }

  // Saves the dragged order as the people's debtIndex. Only people with
  // debts are ordered, so someone new to the debts goes last. The people the
  // current tab hides keep their places; the shown ones fill their own
  // places in the new order
  Future<void> _updateOrder(DebtPageModel model, Map<String, List<Rec>> sections) async {
    final shownIds = [for (final c in [...sections['open']!, ...sections['settled']!]) c['id']];
    final shown = shownIds.toSet();
    final fullOrder = orderDebtContacts(model.debtContacts, 'custom', model).map((c) => c['id']).toList();
    var next = 0;
    setState(() => _draggedSections = sections);
    await ref
        .read(contactsProvider.notifier)
        .reorderContacts([for (final id in fullOrder) shown.contains(id) ? shownIds[next++] : id], 'debtIndex');
    if (mounted) setState(() => _draggedSections = null);
  }

  void _openSingleDebt(Rec contact) =>
      context.pushNamed(RouteNames.debtContact, pathParameters: {'id': '${contact['id']}'});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final model = DebtPageModel(
      contacts: ref.watch(sortedContactsProvider),
      groupedDebts: ref.watch(groupedDebtsProvider),
      transactions: ref.watch(transactionProvider.select((s) => s.transactionList)),
      main: ref.watch(mainCurrencyProvider),
    );
    final sortMode = ref.watch(debtProvider.select((s) => s.sortMode));
    final isReorderActive = sortMode == DEBT_SORT_MODES['CUSTOM'];
    final mainCurrencyName = jsTruthy(model.main.mainCurrency?['name']) ? '${model.main.mainCurrency!['name']}' : 'تومان';

    final allCount = model.debtContacts.length;
    final debtCount = model.debtContacts.where((c) => (model.totals[c['id']] ?? 0) < 0).length;
    final claimCount = model.debtContacts.where((c) => (model.totals[c['id']] ?? 0) > 0).length;
    final tabs = <TabItem>[
      (key: 'all', label: 'همه ($allCount)'),
      (key: 'claim', label: 'طلبکارم ($claimCount)'),
      (key: 'debt', label: 'بدهکارم ($debtCount)'),
    ];

    final filtered = [for (final c in model.contacts) if (model.matchesFilter(c, _filterType)) c];
    final ordered = orderDebtContacts(filtered, sortMode, model);
    final sections = _draggedSections ??
        {
          'open': [for (final c in ordered) if (!model.isSettled(c)) c],
          'settled': [for (final c in ordered) if (model.isSettled(c)) c],
        };

    // What everyone owes the user and what the user owes, each side summed
    // per currency: the main currency's sum, then the others'
    final sideTotals = {'claim': <String, num>{}, 'debt': <String, num>{}};
    for (final contact in model.debtContacts) {
      for (final item in model.balancesOf(contact)) {
        final totals = item.amount > 0 ? sideTotals['claim']! : sideTotals['debt']!;
        totals[item.currencyName] = (totals[item.currencyName] ?? 0) + item.amount.abs();
      }
    }
    final summarySides = [
      for (final (key, title) in [('claim', 'طلب شما'), ('debt', 'بدهی شما')])
        (
          key: key,
          title: title,
          main: sideTotals[key]![mainCurrencyName] ?? 0,
          others: [
            for (final e in sideTotals[key]!.entries)
              if (e.key != mainCurrencyName) (currency: e.key, amount: e.value),
          ],
        ),
    ];
    final hasForeignBalance = summarySides.any((s) => s.others.isNotEmpty);
    // all of it in the main currency, the others at today's rates
    final netTotal = jsNum(model.debtContacts.fold<num>(0, (s, c) => s + (model.totals[c['id']] ?? 0)));

    final menuOptions = [
      OptionItem(key: 'sort', text: 'مرتب‌سازی', icon: 'sort', children: [
        for (final mode in DEBT_SORT_MODES.values)
          OptionItem(key: mode, text: DEBT_SORT_MODE_MAPPER[mode] ?? mode, icon: sortMode == mode ? 'tick' : null),
      ]),
      const OptionItem(key: 'export', text: 'خروجی گرفتن', icon: 'export'),
    ];

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          BaseReturnHeader(
            title: 'بدهی و طلب',
            returnPath: '/tools',
            appendCorner: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                BaseHeaderButton(
                  key: const ValueKey('debt-header-add'),
                  icon: 'add',
                  label: 'افزودن بدهی یا طلب',
                  onPressed: () => showAddDebts(context),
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
                child: AnimatedBuilder(
                  animation: _flip,
                  builder: (context, _) => ListView(
                    padding: EdgeInsets.all(space(4)),
                    children: [
                      if (allCount > 0) ...[
                        _summary(p, summarySides, hasForeignBalance, netTotal, mainCurrencyName),
                        SizedBox(height: space(3)),
                      ],
                      BaseTabSwitcher(
                        key: const ValueKey('debt-tabs'),
                        tabs: tabs,
                        value: _filterType,
                        // like the loans, checks and notes pages' tabs
                        backgroundColor: p.onSurfaceVariant.withValues(alpha: 0.12),
                        onChanged: (tab) => _animateReorder(() => setState(() => _filterType = tab)),
                      ),
                      for (final key in ['open', 'settled'])
                        if (sections[key]!.isNotEmpty) ...[
                          SizedBox(height: space(3)),
                          _sectionHeader(p, key, sections[key]!.length),
                          // each section is its own list: a person can't be
                          // dragged between settled and unsettled
                          if (key != 'settled' || _showSettled) ...[
                            SizedBox(height: space(3)),
                            _list(p, model, sections, key, isReorderActive),
                          ],
                        ],
                      if (filtered.isEmpty)
                        Padding(
                          padding: EdgeInsets.fromLTRB(space(12), space(3), space(12), 0),
                          child: Text('هنوز هیچ بدهی یا طلبی اضافه نکردی!',
                              textAlign: TextAlign.center,
                              style: PoolatoTypography.bodyMedium.copyWith(color: p.textOnMain20)),
                        ),
                    ],
                  ),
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
    List<({String key, String title, num main, List<({String currency, num amount})> others})> sides,
    bool hasForeignBalance,
    num netTotal,
    String mainCurrencyName,
  ) {
    Widget tile(({String key, String title, num main, List<({String currency, num amount})> others}) side) {
      final isClaim = side.key == 'claim';
      final fg = isClaim ? p['on-success-container'] : p.error;
      final mainText = formatNumberWithCommas(side.main);
      return Expanded(
        child: Container(
          key: ValueKey('debt-summary-${side.key}'),
          padding: EdgeInsets.symmetric(vertical: space(2.5), horizontal: space(3)),
          decoration: BoxDecoration(
            color: isClaim ? p['success-container'] : p['error-container'],
            borderRadius: BorderRadius.circular(space(3)),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(fontFamily: kFontFamily, color: fg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(side.title, style: PoolatoTypography.bodySmall.copyWith(color: fg)),
                const SizedBox(height: 2),
                Text.rich(TextSpan(children: [
                  TextSpan(
                    text: mainText.isEmpty ? '0' : mainText,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 24 / 16),
                  ),
                  TextSpan(text: ' $mainCurrencyName', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
                ])),
                for (final other in side.others) ...[
                  const SizedBox(height: 2),
                  Text('+ ${formatNumberWithCommas(other.amount)} ${other.currency}',
                      style: PoolatoTypography.bodySmall.copyWith(fontWeight: FontWeight.w500, color: fg)),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final netColor = netTotal > 0 ? p['on-success-container'] : (netTotal < 0 ? p.error : p.onSurface);
    return Container(
      key: const ValueKey('debt-summary'),
      padding: EdgeInsets.all(space(3)),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [tile(sides[0]), SizedBox(width: space(2)), tile(sides[1])],
            ),
          ),
          SizedBox(height: space(2)),
          // a dashed line in CSS; solid here
          Container(height: 1, color: p['surface-outline-variant']),
          Padding(
            padding: EdgeInsets.fromLTRB(space(1), space(2), space(1), 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(hasForeignBalance ? 'خالص تقریبی کل' : 'خالص کل',
                      style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
                ),
                SizedBox(width: space(2)),
                Text.rich(
                  netTotal == 0
                      ? const TextSpan(text: 'بی‌حساب')
                      : TextSpan(children: [
                          TextSpan(text: formatNumberWithCommas(netTotal.abs())),
                          TextSpan(
                            text: ' $mainCurrencyName ${netTotal > 0 ? 'طلب' : 'بدهی'}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                          ),
                        ]),
                  key: const ValueKey('debt-net'),
                  style: TextStyle(fontFamily: kFontFamily, fontSize: 13, fontWeight: FontWeight.w700, color: netColor),
                ),
              ],
            ),
          ),
          // the foreign balances are converted at today's rates
          if (hasForeignBalance) ...[
            SizedBox(height: space(2)),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: GestureDetector(
                key: const ValueKey('debt-rates'),
                onTap: () => context.pushNamed(RouteNames.currency),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: space(1)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BaseIcon('info-circle.outline', size: 14, color: p.onSurfaceVariant),
                      SizedBox(width: space(1)),
                      Text('مشاهده نرخ‌ها',
                          style: TextStyle(
                              fontFamily: kFontFamily,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              height: 16 / 11,
                              color: p.onSurfaceVariant)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _count(PoolatoColors p, int count) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(color: p['surface-outline-variant'], borderRadius: BorderRadius.circular(999)),
        child: Text('$count',
            style: TextStyle(fontFamily: kFontFamily, fontSize: 11, height: 16 / 11, color: p.onSurfaceVariant)),
      );

  Widget _sectionHeader(PoolatoColors p, String key, int count) {
    final title = key == 'open' ? 'تسویه‌نشده' : 'تسویه‌شده';
    if (key != 'settled') {
      return Padding(
        padding: EdgeInsets.fromLTRB(space(1), space(2), space(1), 0),
        child: Row(
          children: [
            Text(title, style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
            SizedBox(width: space(2)),
            _count(p, count),
          ],
        ),
      );
    }
    return Semantics(
      button: true,
      expanded: _showSettled,
      child: GestureDetector(
        key: const ValueKey('debt-settled-toggle'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _animateReorder(() => setState(() => _showSettled = !_showSettled)),
        child: Padding(
          padding: EdgeInsets.fromLTRB(space(1), space(2), space(1), 0),
          child: Row(
            children: [
              Expanded(child: Text(title, style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurfaceVariant))),
              _count(p, count),
              SizedBox(width: space(1.5)),
              AnimatedRotation(
                turns: _showSettled ? 0.25 : -0.25,
                duration: const Duration(milliseconds: 250),
                curve: Curves.ease,
                child: BaseIcon('chevron-left', size: 16, color: p.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(PoolatoColors p, DebtPageModel model, Map<String, List<Rec>> sections, String key, bool isReorderActive) {
    final list = sections[key]!;
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      buildDefaultDragHandles: false,
      itemCount: list.length,
      proxyDecorator: (child, index, animation) =>
          Transform.scale(scale: 1.02, child: Material(type: MaterialType.transparency, child: child)),
      onReorderItem: (oldIndex, newIndex) {
        final reordered = [...list];
        final moved = reordered.removeAt(oldIndex);
        reordered.insert(newIndex, moved);
        _updateOrder(model, {...sections, key: reordered});
      },
      itemBuilder: (context, index) {
        final contact = list[index];
        final id = contact['id'];
        final offset = (_flipOffsets[id] ?? 0) * (1 - Curves.ease.transform(_flip.value));
        return Padding(
          key: ValueKey(id),
          padding: EdgeInsets.only(bottom: index == list.length - 1 ? 0 : space(3)),
          child: Transform.translate(
            offset: Offset(0, _flip.isAnimating ? offset : 0),
            child: KeyedSubtree(key: _cardKey(id), child: _card(p, model, contact, index, isReorderActive)),
          ),
        );
      },
    );
  }

  Widget _card(PoolatoColors p, DebtPageModel model, Rec contact, int index, bool isReorderActive) {
    const handleDuration = Duration(milliseconds: 250);
    final balances = model.balancesOf(contact);
    final due = balances.isNotEmpty ? nextDueOf(contact) : null;
    return GestureDetector(
      key: ValueKey('debt-card-${contact['id']}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _openSingleDebt(contact),
      child: Container(
        padding: EdgeInsets.symmetric(vertical: space(3), horizontal: space(3.5)),
        decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AnimatedContainer(
                  duration: handleDuration,
                  width: _showDragHandle ? 22 + space(3) : 0,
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
                          padding: EdgeInsetsDirectional.only(end: space(3)),
                          child: BaseIcon('drag', size: 22, color: p.textOnMain30),
                        ),
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon('${contact['color']}')),
                  child: BaseIcon('${contact['icon']}', size: 22, color: const Color(0xFFFAFAFA)),
                ),
                SizedBox(width: space(3)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${contact['name'] ?? ''}',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
                      if (due != null) ...[
                        const SizedBox(height: 2),
                        Text('سررسید ${due.text}',
                            style: PoolatoTypography.bodySmall.copyWith(color: due.isLate ? p.error : p.onSurfaceVariant)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: space(2.5)),
            if (balances.isNotEmpty)
              Wrap(
                spacing: space(1.5),
                runSpacing: space(1.5),
                children: [for (final item in balances) DebtBalancePill(item: item)],
              )
            else
              Text('بی‌حساب', style: PoolatoTypography.bodySmall.copyWith(color: p.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

/// A currency's pill on a debts card: the amount, the currency and طلب /
/// بدهی, green for a claim and red for a debt.
class DebtBalancePill extends StatelessWidget {
  const DebtBalancePill({super.key, required this.item});
  final ConsolidatedBalance item;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isDebt = item.amount < 0;
    final fg = isDebt ? p.error : p['on-success-container'];
    return Container(
      height: 26,
      padding: EdgeInsets.symmetric(horizontal: space(2.5)),
      decoration: BoxDecoration(
        color: isDebt ? p['error-container'] : p['success-container'],
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(item.amountText,
              softWrap: false,
              style: TextStyle(fontFamily: kFontFamily, fontSize: 12, fontWeight: FontWeight.w700, height: 26 / 12, color: fg)),
          SizedBox(width: space(1)),
          Text('${item.currencyName} ${item.statusText}',
              softWrap: false,
              style: TextStyle(fontFamily: kFontFamily, fontSize: 10, fontWeight: FontWeight.w500, color: fg)),
        ],
      ),
    );
  }
}
