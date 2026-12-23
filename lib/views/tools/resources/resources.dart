// Port of views/tools/resources/resources.vue (1.25): the wallets page.
// Header with add, transfer and the sort menu (round buttons, no shadows on
// this page); a summary card with the total in the main currency (+ the
// breakdown when there are foreign currencies); the wallet cards, draggable
// by their handle in custom sort mode; add and transfer buttons.
//
// Changing the sort mode slides the cards from their old places to the new
// order (the Vue FLIP animation). Transfer opens add transaction on its
// transfer tab. Tapping a wallet slides in its transactions page
// ([ResourcePage]).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_header_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/general/options.dart';
import '../../../components/shared/titled_transaction_list.dart';
import '../../../composables/use_main_currency.dart';
import '../../../constants/resource_sort.dart';
import '../../../stores/resource/resource_notifier.dart';
import '../../../stores/transaction/transaction_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/js_values.dart';
import '../../add_resource/add_bank_resource.dart';
import '../../add_resource/add_non_bank_resource.dart';
import '../../add_resource/add_resource_view.dart';
import '../../add_resource/resource_form_parts.dart';
import '../../add_transaction/add_transaction_view.dart';
import 'currencies_breakdown.dart';

const List<String> _rialToman = ['ریال', 'تومان'];

/// edit-resource.component.vue: the resource's own type picks the form;
/// resources without a type are bank wallets.
Future<ResourceFormResult?> openEditResource(BuildContext context, Map<String, dynamic> resource) {
  final isBank = (resource['type'] ?? 'bank') == 'bank';
  return isBank
      ? showAddBankResource(context, existingResource: resource)
      : showAddNonBankResource(context, existingResource: resource);
}

/// The selected wallet's transactions (titled-transaction-list in
/// resources.vue): its colour, name and balance, with its edit button.
class ResourcePage extends ConsumerWidget {
  const ResourcePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resource = ref.watch(selectedResourceProvider);
    // deleted from its edit form: the page closes
    if (resource == null) return const SizedBox.shrink();
    return Material(
      child: TitledTransactionList(
        transactions: ref.watch(selectedResourceTransactionsProvider),
        title: '${resource['name']}',
        filter: 'آخرین تراکنش‌ها',
        headerBackground: '${resource['color']}',
        onClose: () => Navigator.of(context).pop(),
        corner: GestureDetector(
          key: const ValueKey('resource-page-edit'),
          behavior: HitTestBehavior.opaque,
          onTap: () async {
            final navigator = Navigator.of(context);
            final result = await openEditResource(context, resource);
            if (result == ResourceFormResult.deleted) navigator.pop();
          },
          child: Row(
            children: [
              const BaseIcon('edit', size: 22, color: Colors.white),
              SizedBox(width: space(2)),
              Text('ویرایش کیف پول', style: PoolatoTypography.bodyMedium.copyWith(color: Colors.white)),
            ],
          ),
        ),
        amount: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatNumberWithCommas(resource['currentBalance']),
              style: const TextStyle(fontFamily: kFontFamily, fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white),
            ),
            Text('${resource['currency'] ?? ''}',
                style: PoolatoTypography.bodyMedium.copyWith(color: const Color(0xFFEAEAEA))),
          ],
        ),
      ),
    );
  }
}

class ResourcesView extends ConsumerStatefulWidget {
  const ResourcesView({super.key});

  @override
  ConsumerState<ResourcesView> createState() => _ResourcesViewState();
}

class _ResourcesViewState extends ConsumerState<ResourcesView> with SingleTickerProviderStateMixin {
  static const int _reorderAnimationMs = 500;

  // read once: dispose() must not use ref
  late final ResourceNotifier _resourceStore;

  @override
  void initState() {
    super.initState();
    _resourceStore = ref.read(resourceProvider.notifier);
  }

  /// The dragged order, shown until the store has the new indexes.
  List<Map<String, dynamic>>? _draggedList;

  bool get _isReorderActive => ref.read(resourceProvider).sortMode == RESOURCE_SORT_MODES['CUSTOM'];

  // Shown/hidden only once the wallets finished moving to the new order, so
  // the handle doesn't shift the cards sideways mid-animation
  late bool _showDragHandle = _isReorderActive;
  Timer? _dragHandleTimer;

  // FLIP: each card's offset from its old place, animated to zero
  final Map<Object?, GlobalKey> _cardKeys = {};
  Map<Object?, double> _flipOffsets = {};
  late final AnimationController _flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _reorderAnimationMs),
  );

  @override
  void dispose() {
    _dragHandleTimer?.cancel();
    _flip.dispose();
    // leaving the page must not leave the wallet preselected for add
    // transaction (onUnmounted)
    final store = _resourceStore;
    Future.microtask(() => store.selectResourceById(''));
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

  void _handleMenuAction(String key) {
    if (!RESOURCE_SORT_MODES.values.contains(key)) return;
    if (key == ref.read(resourceProvider).sortMode) return;
    _animateReorder(() => _resourceStore.setSortMode(key));
    final active = key == RESOURCE_SORT_MODES['CUSTOM'];
    _dragHandleTimer?.cancel();
    _dragHandleTimer = Timer(const Duration(milliseconds: _reorderAnimationMs), () {
      if (mounted) setState(() => _showDragHandle = active);
    });
  }

  // Saves the dragged order as the wallets' indexes (synced to the server)
  void _updateOrder(List<Map<String, dynamic>> list, int oldIndex, int newIndex) {
    final reordered = [...list];
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    setState(() => _draggedList = reordered);

    final updates = <Future<void>>[];
    for (var index = 0; index < reordered.length; index++) {
      final resource = reordered[index];
      if (resource['index'] == index) continue;
      updates.add(_resourceStore.editResource({...resource, 'index': index}));
    }
    // Promise.allSettled
    Future.wait(updates.map((f) => f.catchError((_) {}))).then((_) {
      if (mounted) setState(() => _draggedList = null);
    });
  }

  Future<void> _showResourceTransactions(Map<String, dynamic> resource) async {
    _resourceStore.selectResourceById('${resource['id']}');
    await Navigator.of(context).push(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 400),
      reverseTransitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (_, _, _) => const ResourcePage(),
      transitionsBuilder: (_, animation, _, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero)
            .animate(CurvedAnimation(parent: animation, curve: const Cubic(0.54, 0.35, 0.29, 0.99))),
        child: child,
      ),
    ));
    if (mounted) _resourceStore.selectResourceById('');
  }

  // add transaction, opened on its transfer tab
  static const Map<String, dynamic> _transferPrefill = {'type': 'transfer'};

  Future<void> _handleTransferClick() async {
    await showAddTransaction(context, prefill: _transferPrefill);
  }

  List<CurrencyBreakdownItem> _currencyBreakdownList(Map<Object?, num> totalBalance, MainCurrency main) {
    final result = <CurrencyBreakdownItem>[];
    num rialTomanTotal = 0;
    for (final entry in totalBalance.entries) {
      if (_rialToman.contains(entry.key)) {
        rialTomanTotal += main.convertToMainCurrency(entry.value, entry.key);
      } else {
        result.add((
          currency: entry.key,
          amount: entry.value,
          amountInMain: main.convertToMainCurrency(entry.value, entry.key),
          isMain: false,
        ));
      }
    }
    if (rialTomanTotal > 0) {
      result.insert(0, (
        currency: main.mainCurrency?['name'],
        amount: rialTomanTotal,
        amountInMain: rialTomanTotal,
        isMain: true,
      ));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sortedResources = ref.watch(sortedResourcesProvider);
    final totalBalance = ref.watch(totalBalanceProvider);
    final mainCurrency = ref.watch(mainCurrencyProvider);
    final sortMode = ref.watch(resourceProvider.select((s) => s.sortMode));
    final isReorderActive = sortMode == RESOURCE_SORT_MODES['CUSTOM'];
    final resourceList = _draggedList ?? sortedResources;

    final mainCurrencyName = mainCurrency.mainCurrency?['name'];
    final hasOtherThanMain = totalBalance.keys.any((c) => !_rialToman.contains(c));
    // every wallet's balance, in the main currency
    num totalInMain = 0;
    for (final entry in totalBalance.entries) {
      final converted = mainCurrency.convertToMainCurrency(entry.value, entry.key);
      totalInMain += jsTruthy(converted) ? converted : 0;
    }
    final totalBalanceAmount = formatNumberWithCommas(jsRound(totalInMain));

    String? sortIcon(String mode) => sortMode == mode ? 'tick' : null;
    final menuOptions = [
      OptionItem(key: 'sort', text: 'مرتب‌سازی', icon: 'sort', children: [
        OptionItem(
          key: RESOURCE_SORT_MODES['BALANCE']!,
          text: 'بر اساس موجودی',
          icon: sortIcon(RESOURCE_SORT_MODES['BALANCE']!),
        ),
        OptionItem(
          key: RESOURCE_SORT_MODES['CUSTOM']!,
          text: 'دستی',
          icon: sortIcon(RESOURCE_SORT_MODES['CUSTOM']!),
        ),
      ]),
    ];

    return Column(
      children: [
        BaseReturnHeader(
          title: 'کیف پول‌ها',
          returnPath: '/tools',
          appendCorner: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              BaseHeaderButton(
                key: const ValueKey('resources-header-add'),
                icon: 'add',
                label: 'افزودن کیف پول',
                hasShadow: false,
                onPressed: () => showAddResourceFlow(context, ref),
              ),
              SizedBox(width: space(3)),
              BaseHeaderButton(
                key: const ValueKey('resources-header-transfer'),
                icon: 'transfer',
                label: 'انتقال بین حساب‌ها',
                hasShadow: false,
                onPressed: _handleTransferClick,
              ),
              SizedBox(width: space(3)),
              // matches the round header buttons
              Options(
                size: 40,
                iconSize: 20,
                triggerColor: p.surfaceContainer,
                iconColor: p.onSurface,
                hasShadow: false,
                options: menuOptions,
                onOptionClick: _handleMenuAction,
              ),
            ],
          ),
        ),
        Expanded(
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
            child: AnimatedBuilder(
              animation: _flip,
              builder: (context, _) => ReorderableListView.builder(
                padding: EdgeInsets.all(space(4)),
                buildDefaultDragHandles: false,
                itemCount: resourceList.length,
                onReorderItem: (oldIndex, newIndex) => _updateOrder(resourceList, oldIndex, newIndex),
                proxyDecorator: (child, index, animation) =>
                    Transform.scale(scale: 1.02, child: Material(type: MaterialType.transparency, child: child)),
                header: Padding(
                  padding: EdgeInsets.only(bottom: space(4)),
                  child: _summary(
                    p,
                    totalBalanceAmount: totalBalanceAmount,
                    mainCurrencyName: mainCurrencyName,
                    hasOtherThanMain: hasOtherThanMain,
                    onBreakdown: () => showCurrenciesBreakdown(
                      context,
                      currencyBreakdownList: _currencyBreakdownList(totalBalance, mainCurrency),
                      mainCurrencyName: mainCurrencyName == null ? null : '$mainCurrencyName',
                    ),
                  ),
                ),
                footer: Padding(
                  padding: EdgeInsets.only(top: space(4)),
                  child: _buttons(p),
                ),
                itemBuilder: (context, index) {
                  final resource = resourceList[index];
                  final id = resource['id'];
                  final offset = (_flipOffsets[id] ?? 0) * (1 - Curves.ease.transform(_flip.value));
                  return Padding(
                    key: ValueKey(id),
                    padding: EdgeInsets.only(bottom: index == resourceList.length - 1 ? 0 : space(4)),
                    child: Transform.translate(
                      offset: Offset(0, _flip.isAnimating ? offset : 0),
                      child: KeyedSubtree(
                        key: _cardKey(id),
                        child: _resourceCard(p, resource, index, mainCurrency, isReorderActive),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _resourceCard(
    PoolatoColors p,
    Map<String, dynamic> resource,
    int index,
    MainCurrency mainCurrency,
    bool isReorderActive,
  ) {
    const duration = Duration(milliseconds: 250);
    return GestureDetector(
      key: ValueKey('resource-${resource['id']}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _showResourceTransactions(resource),
      child: Container(
        constraints: const BoxConstraints(minHeight: 100),
        padding: EdgeInsets.all(space(4)),
        decoration: BoxDecoration(
          color: p.surfaceContainer,
          borderRadius: BorderRadius.circular(space(2)),
        ),
        child: Row(
          children: [
            // collapsed, with the card's gap cancelled, so showing/hiding it
            // slides the content instead of jumping
            AnimatedContainer(
              duration: duration,
              width: _showDragHandle ? 22 + space(3) : 0,
              child: AnimatedOpacity(
                duration: duration,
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
              width: 54,
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.icon('${resource['color']}'),
                borderRadius: BorderRadius.circular(space(4)),
              ),
              child: BaseIcon('${resource['icon']}', size: 28, color: p.textOnMinor10),
            ),
            SizedBox(width: space(2)),
            Expanded(child: _balance(p, resource, mainCurrency)),
          ],
        ),
      ),
    );
  }

  Widget _balance(PoolatoColors p, Map<String, dynamic> resource, MainCurrency mainCurrency) {
    final isForeign = !_rialToman.contains(resource['currency']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          '${resource['name'] ?? ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontFamily: kFontFamily, fontSize: 16, fontWeight: FontWeight.w600, color: p.textOnMain10),
        ),
        SizedBox(height: space(1)),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: space(1),
          children: [
            Text(
              formatNumberWithCommas(resource['currentBalance']),
              style: TextStyle(fontFamily: kFontFamily, fontSize: 16, color: p.textOnMain10),
            ),
            Text(
              '${resource['currency'] ?? ''}',
              style: TextStyle(fontFamily: kFontFamily, fontSize: 14, color: p.textOnMain30),
            ),
            if (isForeign)
              Text(
                '( معادل ${formatNumberWithCommas(jsRound(mainCurrency.convertToMainCurrency(jsNumber(resource['currentBalance']), resource['currency'])))} ${mainCurrency.mainCurrency?['name'] ?? ''} )',
                softWrap: false,
                style: TextStyle(fontFamily: kFontFamily, fontSize: 13, color: p.textOnMain30),
              ),
          ],
        ),
      ],
    );
  }

  /// .resources-summary: موجودی کل کیف پول‌ها, (سایر ارزها) and the amount
  /// in the main currency, with the wallet icon.
  Widget _summary(
    PoolatoColors p, {
    required String totalBalanceAmount,
    required Object? mainCurrencyName,
    required bool hasOtherThanMain,
    required VoidCallback onBreakdown,
  }) {
    return Container(
      padding: EdgeInsets.all(space(4)),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(space(4))),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('موجودی کل کیف پول‌ها',
                        style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant)),
                    if (hasOtherThanMain) ...[
                      SizedBox(width: space(1)),
                      GestureDetector(
                        key: const ValueKey('resources-breakdown'),
                        onTap: onBreakdown,
                        child: Text(
                          '(سایر ارزها)',
                          style: PoolatoTypography.vBodySmall.copyWith(
                            color: p.primary,
                            decoration: TextDecoration.underline,
                            decorationColor: p.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                SizedBox(height: space(1)),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        totalBalanceAmount,
                        key: const ValueKey('resources-total'),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface),
                      ),
                    ),
                    SizedBox(width: space(1)),
                    Text('${mainCurrencyName ?? ''}',
                        style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant)),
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
            child: BaseIcon('wallet', size: 24, color: p['on-info-container']),
          ),
        ],
      ),
    );
  }

  Widget _buttons(PoolatoColors p) {
    Widget button(String key, String icon, Color color, String label, VoidCallback onTap) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              key: ValueKey(key),
              onTap: onTap,
              child: Container(
                width: 86,
                height: 86,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                child: BaseIcon(icon, size: 38, color: p.textOnMinor10),
              ),
            ),
            SizedBox(height: space(2)),
            Text(label, style: PoolatoTypography.caption.copyWith(color: p.textOnMain40)),
          ],
        );

    return Padding(
      padding: EdgeInsets.fromLTRB(space(6), space(4), space(6), space(8)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          button('resources-add', 'add', p.primary, 'افزودن کیف پول', () => showAddResourceFlow(context, ref)),
          SizedBox(width: space(14)),
          button('resources-transfer', 'transfer', p.secondary, 'انتقال بین حساب‌ها', _handleTransferClick),
        ],
      ),
    );
  }
}
