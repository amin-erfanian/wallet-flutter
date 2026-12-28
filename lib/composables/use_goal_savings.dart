// Port of composables/useGoalSavings.composable.js (client 1.25.2).
// What a goal holds, worked out from its entries: each wallet or asset keeps
// its own unit, and is valued in the goal's currency at today's price.
//
// Every unit converts through Toman (wallets by their currency's rate, assets
// by priceInIRT), so valueInCurrency is the one place a new kind of unit
// would need to be taught.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../stores/assets/assets_notifier.dart' show assetsProvider;
import '../stores/goal/goal_notifier.dart';
import '../stores/resource/resource_notifier.dart';
import '../utilities/data_convertor_utilities.dart';
import '../utilities/goal_timeline_utilities.dart';
import '../utilities/goal_utilities.dart';
import '../utilities/jalaali_calculations.dart' show getCurrentJalaaliDateTime;
import '../utilities/js_values.dart';
import 'use_main_currency.dart';

class GoalSourceTypes {
  static const resource = 'resource';
  static const asset = 'asset';
}

// legend colors for the sources, in order (--icon-color-*)
const List<String> _shareColors = [
  'sky-blue',
  'banana',
  'peacock',
  'tangerine',
  'steel-blue',
  'flamingo',
  'basil',
  'mauve',
];

// float math leaves noise in sums (0.1 + 0.2)
num _round(num value) => jsNum(double.parse(value.toStringAsFixed(assetSizeDecimals)));

String _sourceKey(Map<String, dynamic> s) => '${s['sourceType']}:${s['source']}';

/// How much an entry adds to what's set aside: + for set, - for unset
num _signedAmount(Map<String, dynamic> entry) {
  final amount = jsNumber(entry['amount']);
  return (entry['type'] == 'unset' ? -1 : 1) * (amount.isNaN ? 0 : amount);
}

num _numOr0(Object? v) {
  final n = jsNumber(v);
  return n.isNaN ? 0 : n;
}

/// The wallet or asset an entry points at, as the goal pages show it.
typedef GoalSourceDetails = ({String name, String unit, String icon, String? color, num total, bool exists});

/// A wallet or asset holding part of a goal (goalSources).
class GoalSource {
  const GoalSource({
    required this.key,
    required this.sourceType,
    required this.source,
    required this.amount,
    required this.details,
    required this.value,
    required this.percent,
    required this.color,
  });

  final String key;
  final String sourceType;
  final String source;

  /// in the source's unit
  final num amount;
  final GoalSourceDetails details;

  /// in the goal's currency; null for an asset without a price
  final num? value;

  /// of the valued total
  final int percent;

  /// the legend colour (--icon-color-*)
  final String color;

  String get name => details.name;
  String get unit => details.unit;
  String get icon => details.icon;
  bool get exists => details.exists;

  /// the wallet's own colour
  String? get iconColor => details.color;
}

/// A source's part of a [GoalTimelineDay]; [color]: the legend colour.
typedef GoalTimelineDayShare = ({String key, String name, String color, num value, int percent});

/// What a goal held on a day with entries (goalTimeline).
typedef GoalTimelineDay = ({String date, num total, bool isReached, List<GoalTimelineDayShare> shares});

const _rialToman = ['تومان', 'ریال'];

class GoalSavings {
  const GoalSavings({
    required this.goalState,
    required this.resourceList,
    required this.myAssets,
    required this.mainCurrency,
  });

  final GoalState goalState;
  final List<Rec> resourceList;
  final List<Rec> myAssets;
  final MainCurrency mainCurrency;

  Rec? _find(List<Rec> list, Object? id) {
    for (final saved in list) {
      if (saved['id'] == id) return saved;
    }
    return null;
  }

  GoalSourceDetails sourceDetails(Map<String, dynamic> s) {
    if (s['sourceType'] == GoalSourceTypes.asset) {
      final asset = _find(myAssets, s['source']);
      String name() {
        for (final key in ['title', 'name']) {
          if (jsTruthy(asset?[key])) return '${asset![key]}';
        }
        return 'دارایی';
      }

      return (
        name: asset != null ? name() : 'دارایی حذف شده',
        unit: jsTruthy(asset?['unit']) ? '${asset!['unit']}' : 'واحد',
        icon: 'assets',
        color: null,
        total: _numOr0(asset?['count']),
        exists: asset != null && asset['isDeleted'] != true,
      );
    }

    final resource = _find(resourceList, s['source']);
    return (
      name: resource?['name'] != null ? '${resource!['name']}' : 'کیف پول حذف شده',
      unit: resource?['currency'] != null ? '${resource!['currency']}' : '',
      icon: resource?['icon'] != null ? '${resource!['icon']}' : 'wallet',
      color: resource?['color'] as String?,
      total: _numOr0(resource?['currentBalance']),
      exists: resource != null && resource['isDeleted'] != true,
    );
  }

  /// amount of a wallet's currency or of an asset, in [currencyName] at
  /// today's price; null when an asset has no price to value it by
  num? valueInCurrency(Map<String, dynamic> s, num amount, Object? currencyName) {
    num orZero(num v) => (v.isNaN || v == 0) ? 0 : v;
    if (s['sourceType'] == GoalSourceTypes.asset) {
      final asset = _find(myAssets, s['source']);
      final price = jsNumber(asset?['priceInIRT']);
      if (!jsTruthy(price)) return null;
      return orZero(mainCurrency.convertToCurrency(amount * price, 'تومان', currencyName));
    }

    final resource = _find(resourceList, s['source']);
    if (resource == null) return null;
    return orZero(mainCurrency.convertToCurrency(amount, resource['currency'], currencyName));
  }

  /// source key -> amount set aside, from these entries
  Map<String, ({String sourceType, String source, num amount})> _netBySource(Iterable<Rec> entries) {
    final bySource = <String, ({String sourceType, String source, num amount})>{};
    for (final entry in entries) {
      final key = _sourceKey(entry);
      final saved = bySource[key] ?? (sourceType: '${entry['sourceType']}', source: '${entry['source']}', amount: 0);
      bySource[key] = (sourceType: saved.sourceType, source: saved.source, amount: _round(saved.amount + _signedAmount(entry)));
    }
    return bySource;
  }

  /// Each wallet and asset holding part of the goal, largest value first.
  List<GoalSource> goalSources(Rec? goal) {
    if (goal == null) return const [];
    final held = [
      for (final h in _netBySource(goalState.entriesOfGoal(goal['id'])).values)
        if (h.amount > 0) h,
    ];
    final valued = [
      for (final h in held)
        (
          held: h,
          details: sourceDetails({'sourceType': h.sourceType, 'source': h.source}),
          value: valueInCurrency({'sourceType': h.sourceType, 'source': h.source}, h.amount, goal['currency']),
        ),
    ];
    // (b.value ?? -1) - (a.value ?? -1), stable like JS sort
    final sorted = [...valued];
    _stableSortDesc(sorted, (x) => x.value ?? -1);

    final total = sorted.fold<num>(0, (sum, s) => sum + (s.value ?? 0));
    return [
      for (var index = 0; index < sorted.length; index++)
        GoalSource(
          key: '${sorted[index].held.sourceType}:${sorted[index].held.source}',
          sourceType: sorted[index].held.sourceType,
          source: sorted[index].held.source,
          amount: sorted[index].held.amount,
          details: sorted[index].details,
          value: sorted[index].value,
          percent: total != 0 && jsTruthy(sorted[index].value)
              ? jsRound(sorted[index].value! / total * 100).toInt()
              : 0,
          color: _shareColors[index % _shareColors.length],
        ),
    ];
  }

  static void _stableSortDesc<T>(List<T> list, num Function(T) key) {
    final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])];
    indexed.sort((a, b) {
      final d = key(b.$2) - key(a.$2);
      if (d != 0) return d.sign.toInt();
      return a.$1 - b.$1;
    });
    for (var i = 0; i < list.length; i++) {
      list[i] = indexed[i].$2;
    }
  }

  /// What the goal holds today, in its own currency. A reached goal holds
  /// nothing anymore: what it held when it was reached.
  num goalSavedAmount(Rec? goal) => goal?['isReached'] == true
      ? goalState
          .entriesOfGoal(goal!['id'])
          .where((entry) => entry['isRelease'] == true)
          .fold<num>(0, (sum, entry) => sum + _numOr0(entry['valueAtTime']))
      : goalSources(goal).fold<num>(0, (sum, s) => sum + (s.value ?? 0));

  /// 0-100, whole percent.
  int goalProgress(Rec? goal) => goal == null
      ? 0
      : getGoalProgress(savedAmount: goalSavedAmount(goal), targetAmount: goal['targetAmount']);

  /// What the goal held on each day with entries, and holds today unless it's
  /// reached (see getGoalTimeline), with
  /// each share's name, legend colour and percent. The sources it holds now
  /// have the colours of [goalSources].
  List<GoalTimelineDay> goalTimeline(Rec? goal) {
    if (goal == null) return const [];
    final currency = goal['currency'];
    final points = getGoalTimeline(goalState.entriesOfGoal(goal['id']), (sourceType, source) {
      final held = {'sourceType': sourceType, 'source': source};
      final unit = sourceDetails(held).unit;
      return (
        price: valueInCurrency(held, 1, currency),
        isFixed: sourceType == GoalSourceTypes.resource &&
            unit.isNotEmpty &&
            (unit == currency || (_rialToman.contains(unit) && _rialToman.contains(currency))),
      );
    }, today: getCurrentJalaaliDateTime());

    final order = {
      for (final source in goalSources(goal)) source.key,
      for (final point in points)
        for (final share in point.shares) share.key,
    }.toList();
    return [
      for (final point in points)
        (
          date: point.date,
          total: point.total,
          isReached: point.isReached,
          shares: [
            for (final share in point.shares)
              (
                key: share.key,
                name: sourceDetails({'sourceType': share.sourceType, 'source': share.source}).name,
                color: _shareColors[order.indexOf(share.key) % _shareColors.length],
                value: share.value,
                percent: point.total != 0 ? jsRound(share.value / point.total * 100).toInt() : 0,
              ),
          ],
        ),
    ];
  }

  /// How much of a wallet or an asset is set aside, by every goal or by one.
  /// [exceptEntryId] leaves out the entry being edited.
  num setAsideFrom(Map<String, dynamic> source, {Object? goalId, Object? exceptEntryId}) {
    final key = _sourceKey(source);
    final entries = goalState.activeGoalEntries.where((entry) =>
        entry['id'] != exceptEntryId &&
        (!jsTruthy(goalId) || entry['goal'] == goalId) &&
        _sourceKey(entry) == key);
    final amount = _netBySource(entries)[key]?.amount ?? 0;
    return amount > 0 ? amount : 0;
  }

  /// What's left of a wallet or an asset that no goal has set aside.
  num freeAmount(Map<String, dynamic> source, {Object? goalId, Object? exceptEntryId}) =>
      _round(sourceDetails(source).total - setAsideFrom(source, goalId: goalId, exceptEntryId: exceptEntryId));
}

final goalSavingsProvider = Provider<GoalSavings>((ref) => GoalSavings(
      goalState: ref.watch(goalProvider),
      resourceList: ref.watch(resourceProvider.select((s) => s.resourceList)),
      myAssets: ref.watch(assetsProvider.select((s) => s.myAssets)),
      mainCurrency: ref.watch(mainCurrencyProvider),
    ));
