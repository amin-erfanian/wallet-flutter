// Port of views/tools/goals/goal-details.vue (route goal-details,
// /tools/goals/:id): what the goal has saved (ring in its colour), the time
// left, the wallets and assets holding it (a stacked bar + list), and its
// history (newest first; tap one to edit it). ثبت تراکنش adds an entry, the
// corner pen edits the goal. The button under it marks the goal as reached
// (isReached), which releases its money, or active again.
//
// The page keeps showing the goal once it's gone from the store: deleting it
// from the edit sheet leaves the page itself. Gone any other way (deleted by
// a sync), the page leaves on its own.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../components/common/base/base_button.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_sheet_header.dart';
import '../../../composables/use_goal_savings.dart';
import '../../../composables/use_main_currency.dart';
import '../../../router/config/route_names.dart';
import '../../../plugins/toast/toast.dart';
import '../../../schemas/goal_schema.dart' show SchemaValidationError;
import '../../../stores/goal/goal_notifier.dart';
import '../../../theme/palette_tokens.dart' show iconColors;
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/bank_logo_utilities.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/error_reporter.dart';
import '../../../utilities/goal_utilities.dart';
import '../../../utilities/js_array.dart';
import 'add_goal.dart';
import 'goal_chart.dart';
import 'goal_entry_form.dart';
import 'goal_item.dart' show formatGoalAmount;
import 'goal_progress_ring.dart';

class GoalDetailsView extends ConsumerStatefulWidget {
  const GoalDetailsView({super.key, required this.goalId});

  final String goalId;

  @override
  ConsumerState<GoalDetailsView> createState() => _GoalDetailsViewState();
}

class _GoalDetailsViewState extends ConsumerState<GoalDetailsView> {
  late Map<String, dynamic>? _goal = ref.read(goalProvider).goalById(widget.goalId);
  bool _isEditGoalOpen = false;
  bool _isSavingReached = false;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    // opened by a link to a goal that's gone (deleted on another device)
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final store = ref.read(goalProvider.notifier);
      if (ref.read(goalProvider).goalById(widget.goalId) == null) await store.loadGoals();
      if (!mounted) return;
      if (ref.read(goalProvider).goalById(widget.goalId) == null) {
        _goToGoals();
      } else {
        await store.loadGoalEntries();
      }
    });
  }

  void _goToGoals() {
    if (_left || !mounted) return;
    _left = true;
    context.goNamed(RouteNames.goals);
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      _goToGoals();
    }
  }

  Future<void> _editGoal() async {
    final goal = _goal;
    if (goal == null) return;
    setState(() => _isEditGoalOpen = true);
    final result = await showAddGoal(context, existingGoal: goal);
    if (!mounted) return;
    setState(() => _isEditGoalOpen = false);
    if (result?.event == 'goal:deleted') _goToGoals();
  }

  Future<void> _openEntry([Map<String, dynamic>? entry]) async {
    final goal = _goal;
    if (goal == null) return;
    await showGoalEntryForm(context, goal: goal, existingEntry: entry);
  }

  // Marking the goal as reached releases what's set aside for it, with an
  // entry for each source at the end of its history; taking it back removes
  // those entries. No confirmation: the same button undoes it
  Future<void> _toggleReached() async {
    final goal = _goal;
    if (goal == null || _isSavingReached) return;
    final isReached = goal['isReached'] != true;
    setState(() => _isSavingReached = true);
    final store = ref.read(goalProvider.notifier);
    try {
      if (isReached) {
        final held = ref.read(goalSavingsProvider).goalSources(goal);
        await store.markGoalReached(goal, [
          for (final s in held) (sourceType: s.sourceType, source: s.source, amount: s.amount, value: s.value),
        ]);
        toast.success(held.isEmpty
            ? 'تبریک! به هدفتان رسیدید.'
            : 'تبریک! به هدفتان رسیدید و مبلغ کنار گذاشته‌شده آزاد شد.');
      } else {
        await store.unmarkGoalReached(goal);
        toast.success('هدف دوباره فعال شد.');
      }
    } on SchemaValidationError {
      // toasted by the store
    } catch (error, stack) {
      reportError(error, stackTrace: stack);
      toast.error('ذخیره تغییرات ناموفق بود. مجددا تلاش کنید.');
    } finally {
      if (mounted) setState(() => _isSavingReached = false);
    }
  }

  // the latest date first; on the same day, the latest recorded first
  List<Rec> _history(GoalState state) {
    final goal = _goal;
    if (goal == null) return const [];
    return jsSorted(state.entriesOfGoal(goal['id']), (a, b) {
      final db = goalDateComparable(b['date']), da = goalDateComparable(a['date']);
      if (db != null && da != null && db != da) return (db - da).sign;
      return '${b['createdAt'] ?? ''}'.compareTo('${a['createdAt'] ?? ''}');
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(goalProvider);
    final savings = ref.watch(goalSavingsProvider);

    ref.listen(goalProvider.select((s) => s.goalById(widget.goalId)), (_, stored) {
      if (stored != null) {
        setState(() => _goal = stored);
      } else if (_goal != null && !_isEditGoalOpen) {
        _goToGoals();
      }
    });

    final goal = _goal;
    final isReached = goal?['isReached'] == true;
    // a reached goal is grayed out
    final color = goal == null ? null : (isReached ? p.onSurfaceVariantLow : p.icon('${goal['color']}'));

    return ColoredBox(
      color: p.surface,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kMaxWidth),
          child: Column(
            children: [
              BaseSheetHeader(
                title: '${goal?['title'] ?? ''}',
                backgroundColor: p.surface,
                onBack: _goBack,
                corner: goal == null
                    ? null
                    : Semantics(
                        button: true,
                        label: 'ویرایش هدف',
                        child: GestureDetector(
                          key: const ValueKey('goal-edit'),
                          onTap: _editGoal,
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Center(child: BaseIcon('pen-2.outline', size: 24, color: p.textOnMain10)),
                          ),
                        ),
                      ),
              ),
              if (goal != null)
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(space(4), space(2), space(4), space(10)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _summary(p, goal, savings, color!),
                              SizedBox(height: space(5)),
                              ..._chart(p, goal, savings),
                              // a reached goal has released its sources
                              if (!isReached) ...[
                                _shares(p, goal, savings),
                                SizedBox(height: space(5)),
                              ],
                              _historyCard(p, _history(state), savings, isFixed: isReached),
                              SizedBox(height: space(5)),
                              const Spacer(),
                              SizedBox(height: space(4)),
                              // a reached goal has released its money: nothing to set aside
                              if (!isReached) ...[
                                BaseButton(
                                  key: const ValueKey('goal-new-entry'),
                                  isBlock: true,
                                  onPressed: () => _openEntry(),
                                  child: const Text('ثبت تراکنش'),
                                ),
                                SizedBox(height: space(2)),
                              ],
                              BaseButton(
                                key: const ValueKey('goal-toggle-reached'),
                                variant: ButtonVariant.tonal,
                                isBlock: true,
                                isLoading: _isSavingReached,
                                onPressed: _toggleReached,
                                child: Text(isReached ? 'برگرداندن به هدف‌های فعال' : 'به این هدف رسیدم'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _divider(PoolatoColors p) => Container(height: 1, color: p['surface-outline-variant']);

  // saved so far, the target, and the time left
  Widget _summary(PoolatoColors p, Rec goal, GoalSavings savings, Color color) {
    // a toman goal shows rial when rial is the main currency, and back
    final main = ref.watch(mainCurrencyProvider);
    final currency = '${main.mainUnitOf(goal['currency']) ?? ''}';
    return Container(
      padding: EdgeInsets.all(space(4)),
      decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r4x)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('مبلغ پس‌انداز شده', style: PoolatoTypography.vLabelSmall.copyWith(color: p.onSurfaceVariant)),
                    SizedBox(height: space(1)),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            formatGoalAmount(savings.goalSavedAmount(goal), main, goal['currency']),
                            key: const ValueKey('goal-saved'),
                            style: PoolatoTypography.vTitleMedium.copyWith(color: p.onSurface),
                          ),
                        ),
                        SizedBox(width: space(1)),
                        Text(currency, style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant)),
                      ],
                    ),
                    SizedBox(height: space(1)),
                    Text(
                      'از هدف ${formatGoalAmount(goal['targetAmount'], main, goal['currency'])} $currency',
                      style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              SizedBox(width: space(2)),
              GoalProgressRing(progress: savings.goalProgress(goal), color: color),
            ],
          ),
          SizedBox(height: space(3)),
          _divider(p),
          SizedBox(height: space(3)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(goal['isReached'] == true ? 'محقق شده' : formatGoalRemainingDays('${goal['date']}'),
                  softWrap: false, style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariant)),
              SizedBox(width: space(2)),
              Text('تاریخ هدف: ${formatGoalDate(goal['date'] as String?)}',
                  softWrap: false, style: PoolatoTypography.vLabelMedium.copyWith(color: p.onSurface)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _card(PoolatoColors p, {required Widget title, required List<Widget> children}) => Container(
        padding: EdgeInsets.all(space(4)),
        decoration: BoxDecoration(color: p.surfaceContainer, borderRadius: BorderRadius.circular(Radii.r3x)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title,
            for (final child in children) ...[SizedBox(height: space(5)), child],
          ],
        ),
      );

  Widget _empty(PoolatoColors p, String text) =>
      Text(text, style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariantLow));

  // what it held over time; a goal reached without any entry won't get one.
  // A reached goal's keeps the goal's colour
  List<Widget> _chart(PoolatoColors p, Rec goal, GoalSavings savings) {
    final timeline = savings.goalTimeline(goal);
    if (timeline.isEmpty && goal['isReached'] == true) return const [];
    final main = ref.watch(mainCurrencyProvider);
    return [
      _card(
        p,
        title: Text('روند پس‌انداز', style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
        children: [
          if (timeline.isEmpty)
            _empty(p, 'با ثبت اولین تراکنش، روند پس‌انداز این هدف اینجا نمایش داده می‌شود.')
          else
            GoalChart(
            points: timeline,
            target: goal['targetAmount'] is num ? goal['targetAmount'] as num : 0,
            color: p.icon('${goal['color']}'),
            currency: '${main.mainUnitOf(goal['currency']) ?? ''}',
            formatAmount: (amount) => formatGoalAmount(amount, main, goal['currency']),
          ),
        ],
      ),
      SizedBox(height: space(5)),
    ];
  }

  // the wallets and assets holding part of the goal
  Widget _shares(PoolatoColors p, Rec goal, GoalSavings savings) {
    final sources = savings.goalSources(goal);
    final main = ref.watch(mainCurrencyProvider);
    final currency = '${main.mainUnitOf(goal['currency']) ?? ''}';
    return _card(
      p,
      title: Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'سهم منابع '),
          TextSpan(
            text: '(دارایی‌های این هدف کجا قرار دارند؟)',
            style: PoolatoTypography.vLabelSmall.copyWith(color: p.onSurfaceVariantLow),
          ),
        ]),
        style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface),
      ),
      children: sources.isEmpty
          ? [_empty(p, 'هنوز از کیف پول‌ها یا دارایی‌ها چیزی برای این هدف کنار گذاشته نشده.')]
          : [
              // RTL: the first (largest) wallet starts on the right
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  height: 8,
                  color: p['surface-outline-variant'],
                  child: LayoutBuilder(
                    builder: (context, constraints) => Row(
                      children: [
                        for (final share in sources)
                          Container(
                            width: constraints.maxWidth * share.percent / 100,
                            color: p.icon(share.color),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              // the card's gap (5) is also the list's
              for (final share in sources) _shareRow(p, share, currency, main, goal['currency']),
            ],
    );
  }

  Widget _shareRow(PoolatoColors p, GoalSource share, String currency, MainCurrency main, Object? goalCurrency) {
    return Row(
      key: ValueKey('goal-share-${share.key}'),
      children: [
        Expanded(
          child: Row(
            children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: p.icon(share.color))),
              SizedBox(width: space(2)),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(share.name,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurface)),
                    SizedBox(height: space(1)),
                    Text('${formatAssetSize(main.toMainUnit(share.amount, share.unit).amount)} ${main.mainUnitOf(share.unit) ?? ''}',
                        softWrap: false, style: PoolatoTypography.vLabelSmall.copyWith(color: p.onSurfaceVariantLow)),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(width: space(2)),
        Text(
          share.value == null ? 'بدون قیمت' : '${formatGoalAmount(share.value, main, goalCurrency)} $currency',
          softWrap: false,
          style: PoolatoTypography.vLabelSmall.copyWith(color: p.onSurfaceVariantLow),
        ),
        SizedBox(width: space(2)),
        Text('${share.percent}%', softWrap: false, style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurface)),
      ],
    );
  }

  // every set and unset, newest first; tap one to edit it (not on a reached
  // goal: its release entries have to match them)
  Widget _historyCard(PoolatoColors p, List<Rec> history, GoalSavings savings, {required bool isFixed}) {
    return _card(
      p,
      title: Text('تاریخچه تراکنش', style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface)),
      children: history.isEmpty
          ? [_empty(p, 'هنوز تراکنشی برای این هدف ثبت نشده.')]
          : [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < history.length; i++)
                    _historyRow(p, history[i], savings,
                        first: i == 0, last: i == history.length - 1, isFixed: isFixed),
                ],
              ),
            ],
    );
  }

  Widget _historyRow(PoolatoColors p, Rec entry, GoalSavings savings,
      {required bool first, required bool last, required bool isFixed}) {
    final details = savings.sourceDetails(entry);
    final isUnset = entry['type'] == goalEntryUnset;
    // a bank logo keeps its own colors, other icons take the wallet's
    final iconColor = details.color == null || details.color == bankLogoColor ? null : iconColors[details.color];
    final note = '${entry['note'] ?? ''}';
    return GestureDetector(
      key: ValueKey('goal-entry-${entry['id']}'),
      behavior: HitTestBehavior.opaque,
      onTap: isFixed ? null : () => _openEntry(entry),
      child: Container(
        padding: EdgeInsets.only(top: first ? 0 : space(3), bottom: last ? 0 : space(3)),
        decoration: BoxDecoration(
          border: first ? null : Border(top: BorderSide(color: p['surface-outline-variant'])),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              padding: EdgeInsets.all(space(1)),
              decoration: BoxDecoration(color: p.surfaceContainerLow, borderRadius: BorderRadius.circular(Radii.r2x)),
              child: BaseIcon(details.icon, key: ValueKey(details.icon), size: 24, color: iconColor),
            ),
            SizedBox(width: space(2)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(getGoalEntryTitle(entry),
                      style: PoolatoTypography.vLabelMedium.copyWith(color: p.onSurface)),
                  SizedBox(height: space(1)),
                  Text('${details.name} · ${formatEntryTime(entry)}',
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: PoolatoTypography.vLabelSmall.copyWith(color: p.onSurfaceVariantLow)),
                  if (note.isNotEmpty) ...[
                    SizedBox(height: space(1)),
                    Text(note,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: PoolatoTypography.vLabelSmall.copyWith(color: p.onSurfaceVariant)),
                  ],
                ],
              ),
            ),
            SizedBox(width: space(2)),
            Text(
              '${isUnset ? '-' : '+'}${formatAssetSize(ref.watch(mainCurrencyProvider).toMainUnit(entry['amount'], details.unit).amount)} ${ref.watch(mainCurrencyProvider).mainUnitOf(details.unit) ?? ''}',
              textDirection: TextDirection.ltr,
              softWrap: false,
              style: PoolatoTypography.vBodySmall.copyWith(color: isUnset ? p.onSurfaceVariant : p.onSurface),
            ),
          ],
        ),
      ),
    );
  }
}
