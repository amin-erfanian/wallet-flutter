// Port of stores/assets/{state,getters}.js.
import '../../constants/asset_sort.dart';
import '../../constants/assess.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../utilities/due_sort_utilities.dart';
import '../../utilities/get_time_difference_utilities.dart';
import '../../utilities/js_values.dart';
import '../../utilities/rec.dart';

/// `Number(value) || 0`
num assetNumber(Object? value) {
  final n = jsNumber(value);
  return n.isNaN ? 0 : jsNum(n);
}

/// A category of the rates (assetsByCategory).
typedef AssetCategory = ({String key, String labelFa, List<Rec> items});

num _numberOrNaN(Object? value) => value == null ? double.nan : jsNumber(value);

int _byIndex(Rec a, Rec b) => compareNumbers(_numberOrNaN(a['index']), _numberOrNaN(b['index']));

num _totalValue(Rec asset) => assetNumber(asset['priceInIRT']) * assetNumber(asset['count']);

// Lower `order` first; assets without one go last, keeping their order
num _order(Rec asset) => asset['order'] == null ? double.infinity : jsNumber(asset['order']);
int _byOrder(Rec a, Rec b) => compareNumbers(_order(a), _order(b));

num _change(Rec asset) => assetNumber(asset['change24h']);
num _price(Rec asset) => assetNumber(asset['priceInIRT']);

final Map<String, RecCompare> _favoriteComparers = {
  'gain': (a, b) => compareNumbers(_change(b), _change(a)),
  'loss': (a, b) => compareNumbers(_change(a), _change(b)),
  'price': (a, b) => compareNumbers(_price(b), _price(a)),
};

/// Without premium, the inactive assets go last (`b.isActive - a.isActive`).
List<Rec> activeAssetsFirst(List<Rec> assets) =>
    sortAlive(assets, (a, b) => compareNumbers(_numberOrNaN(b['isActive']), _numberOrNaN(a['isActive'])));

String _storedMode(String key, Map<String, String> modes) {
  try {
    final stored = localStorage.getItem(key);
    if (modes.values.contains(stored)) return stored!;
  } catch (_) {
    // Storage unavailable: the default order
  }
  return modes['CUSTOM']!;
}

class AssetsState {
  AssetsState({
    this.myAssets = const [],
    this.assetTransactions = const [],
    this.assetsValue = const [],
    this.favoriteAssetsValue = const [],
    this.currencyLastPrice,
    this.sortMode = 'custom',
    this.favoriteSortMode = 'custom',
  });

  factory AssetsState.initial() => AssetsState(
        sortMode: _storedMode(ASSET_SORT_MODE_KEY, ASSET_SORT_MODES),
        favoriteSortMode: _storedMode(FAVORITE_SORT_MODE_KEY, FAVORITE_SORT_MODES),
      );

  /// the user's assets, populated with their rates
  final List<Rec> myAssets;
  final List<Rec> assetTransactions;

  /// every rate: the server's and the user's own (CUSTOM- keys)
  final List<Rec> assetsValue;

  /// the favorite rates' keys, in their own order
  final List<String> favoriteAssetsValue;
  final DateTime? currencyLastPrice;

  /// How the assets page orders assets. A per-device preference, not synced
  final String sortMode;

  /// How the favorite rates are ordered. A per-device preference, not synced
  final String favoriteSortMode;

  AssetsState copyWith({
    List<Rec>? myAssets,
    List<Rec>? assetTransactions,
    List<Rec>? assetsValue,
    List<String>? favoriteAssetsValue,
    DateTime? currencyLastPrice,
    String? sortMode,
    String? favoriteSortMode,
  }) =>
      AssetsState(
        myAssets: myAssets ?? this.myAssets,
        assetTransactions: assetTransactions ?? this.assetTransactions,
        assetsValue: assetsValue ?? this.assetsValue,
        favoriteAssetsValue: favoriteAssetsValue ?? this.favoriteAssetsValue,
        currencyLastPrice: currencyLastPrice ?? this.currencyLastPrice,
        sortMode: sortMode ?? this.sortMode,
        favoriteSortMode: favoriteSortMode ?? this.favoriteSortMode,
      );

  late final List<Rec> sortedAssets = () {
    final assets = sortAlive(myAssets, _byIndex);
    if (sortMode != ASSET_SORT_MODES['VALUE']) return assets;
    // the highest total value first; the sort is stable, so ties keep the index
    return sortAlive(assets, (a, b) => compareNumbers(_totalValue(b), _totalValue(a)));
  }();

  /// in toman
  late final num totalAssetsValue = myAssets.fold<num>(0, (sum, asset) => sum + _totalValue(asset));

  late final List<AssetCategory> assetsByCategory = [
    for (final category in ASSET_CATEGORIES.values)
      if (sortAlive([
        for (final asset in assetsValue)
          if (category['key'] == 'custom'
              ? '${asset['key'] ?? ''}'.startsWith('CUSTOM-')
              : asset['category'] == category['key'])
            asset,
      ], _byOrder)
          case final items when items.isNotEmpty)
        (key: category['key']!, labelFa: category['labelFa']!, items: items),
  ];

  /// In the favorites' own order (the order of their keys, set by dragging),
  /// or by the chosen sort
  late final List<Rec> favoriteAssets = () {
    final assetByKey = {for (final asset in assetsValue) asset['key']: asset};
    final favorites = [for (final key in favoriteAssetsValue) ?assetByKey[key]];
    final comparer = _favoriteComparers[favoriteSortMode];
    // the sort is stable: ties keep the user's order
    return comparer == null ? favorites : sortAlive(favorites, comparer);
  }();

  String get lastCurrencySyncPhrase =>
      getTimeDifference(currencyLastPrice ?? localStorage.getItem('currencyLastSync'), DateTime.now());
}
