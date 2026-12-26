// Port of views/tools/goals/goals.vue (client 1.25.2): the goals page.
// A summary card (every goal's saved amount in the main currency, active
// goals, average progress), the goal cards in the chosen order (by target
// date, or custom: draggable by their handle), and هدف جدید.
// Changing the sort mode slides the cards from their old places to the new
// order (the Vue FLIP animation), like the wallets page.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_header_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_return_header.dart';
import '../../../components/general/options.dart';
import '../../../composables/use_goal_savings.dart';
import '../../../composables/use_main_currency.dart';
import '../../../constants/goal_sort.dart';
import '../../../router/config/route_names.dart';
import '../../../stores/goal/goal_notifier.dart';
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/js_values.dart';
import 'add_goal.dart';
import 'goal_item.dart';

class GoalsView extends ConsumerStatefulWidget {
  const GoalsView({super.key});

  @override
  ConsumerState<GoalsView> createState() => _GoalsViewState();
}

class _GoalsViewState extends ConsumerState<GoalsView> with SingleTickerProviderStateMixin {
  static const int _reorderAnimationMs = 500;

  /// The dragged order, shown until the store has the new indexes.
  List<Rec>? _draggedList;

  bool get _isReorderActive => ref.read(goalProvider).sortMode == GOAL_SORT_MODES['CUSTOM'];

  // Shown/hidden only once the goals finished moving to the new order, so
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
  void initState() {
    super.initState();
    Future.microtask(() {
      final store = ref.read(goalProvider.notifier);
      return Future.wait([store.loadGoals(), store.loadGoalEntries()]);
    });
  }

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
    if (!GOAL_SORT_MODES.values.contains(key)) return;
    if (key == ref.read(goalProvider).sortMode) return;
    _animateReorder(() => ref.read(goalProvider.notifier).setSortMode(key));
    final active = key == GOAL_SORT_MODES['CUSTOM'];
    _dragHandleTimer?.cancel();
    _dragHandleTimer = Timer(const Duration(milliseconds: _reorderAnimationMs), () {
      if (mounted) setState(() => _showDragHandle = active);
    });
  }

  // Saves the dragged order as the goals' indexes; the moved goals get a new
  // lastModified, so the order syncs to the server
  void _updateOrder(List<Rec> list, int oldIndex, int newIndex) {
    final reordered = [...list];
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    setState(() => _draggedList = reordered);
    ref.read(goalProvider.notifier).reorderGoals(reordered).whenComplete(() {
      if (mounted) setState(() => _draggedList = null);
    });
  }

  void _openGoal(Rec goal) => context.pushNamed(RouteNames.goalDetails, pathParameters: {'id': '${goal['id']}'});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(goalProvider);
    final activeGoals = state.activeGoals;
    final savings = ref.watch(goalSavingsProvider);
    final mainCurrency = ref.watch(mainCurrencyProvider);
    final isReorderActive = state.sortMode == GOAL_SORT_MODES['CUSTOM'];
    final goalList = _draggedList ?? activeGoals;

    // every goal's saved amount, in the main currency
    num totalSaved = 0;
    for (final goal in activeGoals) {
      final converted = mainCurrency.convertToMainCurrency(savings.goalSavedAmount(goal), goal['currency']);
      totalSaved += jsTruthy(converted) ? converted : 0;
    }
    final averageProgress = activeGoals.isEmpty
        ? 0
        : jsRound(activeGoals.fold<num>(0, (sum, goal) => sum + savings.goalProgress(goal)) / activeGoals.length).toInt();

    String? sortIcon(String mode) => state.sortMode == mode ? 'tick' : null;
    final menuOptions = [
      OptionItem(key: 'sort', text: 'مرتب‌سازی', icon: 'sort', children: [
        OptionItem(
          key: GOAL_SORT_MODES['DATE']!,
          text: 'بر اساس تاریخ هدف',
          icon: sortIcon(GOAL_SORT_MODES['DATE']!),
        ),
        OptionItem(
          key: GOAL_SORT_MODES['CUSTOM']!,
          text: 'دستی',
          icon: sortIcon(GOAL_SORT_MODES['CUSTOM']!),
        ),
      ]),
    ];

    return ColoredBox(
      color: p.surface,
      child: Column(
        children: [
          BaseReturnHeader(
            title: 'اهداف مالی من',
            returnPath: '/tools',
            // matches the round header buttons
            appendCorner: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                BaseHeaderButton(icon: 'add', label: 'افزودن هدف', onPressed: () => showAddGoal(context)),
                SizedBox(width: space(3)),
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
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(space(4), space(2), space(4), 0),
                      sliver: SliverToBoxAdapter(
                        child: _summary(p, totalSaved, mainCurrency.mainCurrency?['name'], activeGoals.length, averageProgress),
                      ),
                    ),
                    if (activeGoals.isEmpty)
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(space(4), space(5), space(4), 0),
                        sliver: SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(4)),
                            child: Text(
                              'هنوز هدفی ثبت نکرده‌اید. با «هدف جدید» اولین هدف پس‌اندازتان را بسازید.',
                              textAlign: TextAlign.center,
                              style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant),
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(space(4), space(5), space(4), 0),
                        sliver: SliverToBoxAdapter(
                          child: AnimatedBuilder(
                          animation: _flip,
                          builder: (context, _) => ReorderableListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            padding: EdgeInsets.zero,
                            buildDefaultDragHandles: false,
                            itemCount: goalList.length,
                            onReorderItem: (oldIndex, newIndex) => _updateOrder(goalList, oldIndex, newIndex),
                            proxyDecorator: (child, index, animation) =>
                                Transform.scale(scale: 1.02, child: Material(type: MaterialType.transparency, child: child)),
                            itemBuilder: (context, index) {
                              final goal = goalList[index];
                              final id = goal['id'];
                              final offset = (_flipOffsets[id] ?? 0) * (1 - Curves.ease.transform(_flip.value));
                              return Padding(
                                key: ValueKey(id),
                                padding: EdgeInsets.only(bottom: index == goalList.length - 1 ? 0 : space(2)),
                                child: Transform.translate(
                                  offset: Offset(0, _flip.isAnimating ? offset : 0),
                                  child: KeyedSubtree(
                                    key: _cardKey(id),
                                    child: GoalItem(
                                      goal: goal,
                                      showDragHandle: _showDragHandle,
                                      dragHandle: (handle) => ReorderableDragStartListener(
                                        index: index,
                                        enabled: isReorderActive && _showDragHandle,
                                        child: handle,
                                      ),
                                      onTap: () => _openGoal(goal),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          ),
                        ),
                      ),
                    // at the end of the page, or the bottom of the screen with few goals
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(space(4), space(5) + space(4), space(4), space(10)),
                          child: BaseButton(
                            key: const ValueKey('goal-add'),
                            prependIcon: 'add',
                            isBlock: true,
                            onPressed: () => showAddGoal(context),
                            child: const Text('هدف جدید'),
                          ),
                        ),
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

  Widget _summary(PoolatoColors p, num totalSaved, Object? mainCurrencyName, int count, int averageProgress) {
    return Container(
      padding: EdgeInsets.all(space(4)),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r3x)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('مجموع پس‌انداز اهداف', style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant)),
                    SizedBox(height: space(1)),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            formatGoalAmount(totalSaved),
                            key: const ValueKey('goals-total'),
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
                child: BaseIcon('goal', size: 24, color: p['on-info-container']),
              ),
            ],
          ),
          SizedBox(height: space(2)),
          Container(height: 1, color: p['surface-outline-variant']),
          SizedBox(height: space(2)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('$count هدف فعال',
                  softWrap: false, style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariantLow)),
              SizedBox(width: space(2)),
              Text('$averageProgress% میانگین پیشرفت',
                  softWrap: false, style: PoolatoTypography.vLabelMedium.copyWith(color: p.primary)),
            ],
          ),
        ],
      ),
    );
  }
}
