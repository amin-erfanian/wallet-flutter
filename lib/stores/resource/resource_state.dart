// Port of stores/resource/state.js + getters.js.
// Records stay JSON Maps. The getters that need other stores
// (sortedResources by balance uses the main currency, selectedResource,
// totalBalance, currencyGroups) are derived providers in resource_notifier.dart;
// the ones here take what they need as parameters.
import '../../constants/resource_sort.dart';
import '../../index_db/simple_stores.dart' show Rec;
import '../../modules/storage_manager/local_storage.dart';
import '../../utilities/credit_wallet_utilities.dart' show isCreditWallet;
import '../../utilities/js_array.dart';
import '../../utilities/js_values.dart';

export '../../index_db/simple_stores.dart' show Rec;

/// How wallets are ordered everywhere. A per-device preference, not synced.
String readStoredSortMode() {
  final stored = localStorage.getItem(RESOURCE_SORT_MODE_KEY);
  return RESOURCE_SORT_MODES.values.contains(stored) ? stored! : RESOURCE_SORT_MODES['CUSTOM']!;
}

class ResourceState {
  const ResourceState({
    this.resourceList = const [],
    this.selectedResourceId = '',
    this.allResources = const [],
    this.sortMode = 'custom',
  });

  /// Non-deleted wallets (store `resourceList`).
  final List<Rec> resourceList;
  final String selectedResourceId;

  /// Everything in IndexedDB, deleted ones included (store `allResources`).
  final List<Rec> allResources;

  /// RESOURCE_SORT_MODES value.
  final String sortMode;

  ResourceState copyWith({
    List<Rec>? resourceList,
    String? selectedResourceId,
    List<Rec>? allResources,
    String? sortMode,
  }) =>
      ResourceState(
        resourceList: resourceList ?? this.resourceList,
        selectedResourceId: selectedResourceId ?? this.selectedResourceId,
        allResources: allResources ?? this.allResources,
        sortMode: sortMode ?? this.sortMode,
      );

  // ---------- getters (getters.js) ----------

  /// Credit wallets hold no money, only what's owed to a service: they're
  /// apart from the others, so no total or wallet picker counts them unless it
  /// asks for them.
  List<Rec> get creditWallets =>
      jsSorted(resourceList.where((r) => r['isDeleted'] != true && isCreditWallet(r)), compareByIndex);

  /// [convertToMainCurrency] = useMainCurrency().convertToMainCurrency (only
  /// used when sorting by balance).
  List<Rec> sortedResources(num Function(num amount, Object? currency) convertToMainCurrency) {
    final resources = resourceList.where((r) => r['isDeleted'] != true && !isCreditWallet(r));

    // Highest balance first, compared in the main currency. Only orders the
    // list, the wallets' indexes are left as they are
    if (sortMode == RESOURCE_SORT_MODES['BALANCE']) {
      num balanceInMain(Rec r) {
        final balance = jsNumber(r['currentBalance']);
        return convertToMainCurrency(jsTruthy(balance) ? balance : 0, r['currency']);
      }

      return jsSorted(resources, (a, b) {
        final diff = balanceInMain(b) - balanceInMain(a);
        return diff.isNaN ? 0 : diff.sign.toInt();
      });
    }

    return jsSorted(resources, compareByIndex);
  }

  /// Σ currentBalance per currency.
  static Map<Object?, num> totalBalanceOf(List<Rec> sortedResources) {
    final groups = <Object?, num>{};
    for (final resource in sortedResources) {
      final balance = resource['currentBalance'];
      groups[resource['currency']] = jsNum((groups[resource['currency']] ?? 0) + (balance is num ? balance : jsNumber(balance)));
    }
    return groups;
  }

  /// Currencies with their wallet count, most wallets first.
  /// The wallets by currency; toman and rial wallets are one group, in the
  /// main one of the two ([mainUnitOf] = toMainUnit(0, c).currency).
  static List<({Object? currency, int count})> currencyGroupsOf(List<Rec> sortedResources,
      [Object? Function(Object? currency)? mainUnitOf]) {
    final counts = <Object?, int>{};
    for (final res in sortedResources) {
      final currency = mainUnitOf == null ? res['currency'] : mainUnitOf(res['currency']);
      counts[currency] = (counts[currency] ?? 0) + 1;
    }
    return jsSorted(
      [for (final e in counts.entries) (currency: e.key, count: e.value)],
      (a, b) => b.count - a.count,
    );
  }
}
