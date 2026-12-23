// Port of views/tools/goals/goal-source-sheet.vue: picks the wallet or asset
// of a goal entry. set: every wallet and asset, with what's still free in it;
// unset: only those the goal holds part of. Opens on the tab of the current
// pick. Completes with {sourceType, source}.
// Until Phase 12 ports the assets store, the asset tab is hidden
// ([goalAssetsEnabledProvider]).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../components/common/base/base_bottom_sheet.dart';
import '../../../components/common/base/base_icon.dart';
import '../../../components/common/base/base_tab_switcher.dart';
import '../../../composables/use_goal_savings.dart';
import '../../../stores/resource/resource_notifier.dart';
import '../../../theme/palette_tokens.dart' show iconColors;
import '../../../theme/poolato_colors.dart';
import '../../../theme/typography.dart';
import '../../../utilities/bank_logo_utilities.dart';
import '../../../utilities/data_convertor_utilities.dart';
import '../../../utilities/goal_utilities.dart';

typedef GoalSourcePick = ({String sourceType, String source});

Future<GoalSourcePick?> showGoalSourceSheet(
  BuildContext context, {
  required String goalId,
  String entryType = goalEntrySet,
  String? exceptEntryId,
  GoalSourcePick? selected,
}) {
  return showPoolatoSheet<GoalSourcePick>(
    context,
    mutedHandle: true,
    backgroundColor: context.palette.surfaceContainer,
    builder: (_) => GoalSourceSheet(
      goalId: goalId,
      entryType: entryType,
      exceptEntryId: exceptEntryId,
      selected: selected,
    ),
  );
}

const List<TabItem> _typeTabs = [
  (key: GoalSourceTypes.resource, label: 'کیف پول'),
  (key: GoalSourceTypes.asset, label: 'دارایی'),
];

class GoalSourceSheet extends ConsumerStatefulWidget {
  const GoalSourceSheet({
    super.key,
    required this.goalId,
    this.entryType = goalEntrySet,
    this.exceptEntryId,
    this.selected,
  });

  final String goalId;
  final String entryType;

  /// the entry being edited, left out of the amounts
  final String? exceptEntryId;
  final GoalSourcePick? selected;

  @override
  ConsumerState<GoalSourceSheet> createState() => _GoalSourceSheetState();
}

class _GoalSourceSheetState extends ConsumerState<GoalSourceSheet> {
  // opens on the tab of the current pick
  late String _selectedType = widget.selected?.sourceType ?? GoalSourceTypes.resource;

  bool get _isUnset => widget.entryType == goalEntryUnset;

  bool _isSelected(String sourceType, String source) =>
      widget.selected?.sourceType == sourceType && widget.selected?.source == source;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final savings = ref.watch(goalSavingsProvider);
    final assetsEnabled = ref.watch(goalAssetsEnabledProvider);
    final sourceType = assetsEnabled ? _selectedType : GoalSourceTypes.resource;
    final isAsset = sourceType == GoalSourceTypes.asset;

    final ids = isAsset
        ? [for (final asset in ref.watch(goalAssetsProvider)) '${asset['id']}']
        : [for (final resource in ref.watch(sortedResourcesProvider)) '${resource['id']}'];

    final items = [
      for (final source in ids)
        (
          source: source,
          details: savings.sourceDetails({'sourceType': sourceType, 'source': source}),
          amount: _isUnset
              ? savings.setAsideFrom({'sourceType': sourceType, 'source': source},
                  goalId: widget.goalId, exceptEntryId: widget.exceptEntryId)
              : savings.freeAmount({'sourceType': sourceType, 'source': source}, exceptEntryId: widget.exceptEntryId),
        ),
    ].where((item) => !_isUnset || item.amount > 0).toList();

    final emptyText = _isUnset
        ? (isAsset ? 'از هیچ دارایی‌ای برای این هدف کنار گذاشته نشده.' : 'از هیچ کیف پولی برای این هدف کنار گذاشته نشده.')
        : (isAsset ? 'هیچ دارایی‌ای ندارید!' : 'هیچ کیف پولی ندارید!');

    return Padding(
      padding: EdgeInsets.fromLTRB(space(4), space(2), space(4), space(8)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _isUnset ? 'آزاد کردن از' : 'کنار گذاشتن از',
            textAlign: TextAlign.center,
            style: PoolatoTypography.vTitleSmall.copyWith(color: p.onSurface),
          ),
          if (assetsEnabled) ...[
            SizedBox(height: space(4)),
            BaseTabSwitcher(tabs: _typeTabs, value: _selectedType, onChanged: (v) => setState(() => _selectedType = v)),
          ],
          SizedBox(height: space(4)),
          if (items.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: space(6)),
              child: Text(
                emptyText,
                textAlign: TextAlign.center,
                style: PoolatoTypography.vBodySmall.copyWith(color: p.onSurfaceVariantLow),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: items.length,
                separatorBuilder: (_, _) => SizedBox(height: space(2)),
                itemBuilder: (context, i) {
                  final item = items[i];
                  final selected = _isSelected(sourceType, item.source);
                  final color = item.details.color;
                  // a bank logo keeps its own colors, other icons take theirs
                  final iconColor = color == null || color == bankLogoColor ? null : iconColors[color];
                  return GestureDetector(
                    key: ValueKey('goal-source-${item.source}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).pop<GoalSourcePick>((sourceType: sourceType, source: item.source)),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.ease,
                      padding: EdgeInsets.all(space(3)),
                      decoration: BoxDecoration(
                        color: selected ? p['primary-container'] : null,
                        border: Border.all(color: selected ? p.primary : p['surface-outline-variant']),
                        borderRadius: BorderRadius.circular(Radii.r3x),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 32,
                            height: 32,
                            child: Center(
                              child: BaseIcon(item.details.icon, key: ValueKey(item.details.icon), size: 28, color: iconColor),
                            ),
                          ),
                          SizedBox(width: space(3)),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.details.name,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: PoolatoTypography.vLabelMedium.copyWith(color: p.onSurface),
                                ),
                                SizedBox(height: space(1)),
                                Text(
                                  '${_isUnset ? 'کنار گذاشته:' : 'آزاد:'} ${formatAssetSize(item.amount)} ${item.details.unit}',
                                  softWrap: false,
                                  style: PoolatoTypography.vLabelSmall.copyWith(color: p.onSurfaceVariantLow),
                                ),
                              ],
                            ),
                          ),
                          if (selected) ...[
                            SizedBox(width: space(3)),
                            Container(
                              width: 20,
                              height: 20,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(shape: BoxShape.circle, color: p.primary),
                              child: const BaseIcon('tick', size: 16, color: Color(0xFFFAFAFA)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
