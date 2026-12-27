// Port of stores/assets/actions.js (Pinia store `assets`; state and getters
// in assets_state.dart). Same action names, toasts and thrown errors. Left
// out, as nothing uses them: updateAsset, groupedAssetsByKey.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/asset_sort.dart';
import '../../index_db/assets.dart';
import '../../index_db/simple_stores.dart';
import '../../libs/object_id.dart';
import '../../modules/event_bus/event_bus.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../plugins/toast/toast.dart';
import '../../schemas/asset_schema.dart';
import '../../services/assets_service.dart' as assets_service;
import '../../utilities/data_convertor_utilities.dart' show assetSizeDecimals;
import '../../utilities/error_reporter.dart';
import '../../utilities/is_premium_user_utilities.dart';
import '../../utilities/js_values.dart';
import '../user/user_notifier.dart';
import 'assets_state.dart';

export '../../utilities/rec.dart';
export 'assets_state.dart';

/// What the Vue actions throw as `{ message }`.
class AssetError implements Exception {
  const AssetError(this.message);

  final String message;

  @override
  String toString() => message;
}

const _notEnoughToSell = AssetError('شما به میزانی کافی برای فروش از این دارایی ندارید.');
const _relatedAssetIsEmpty = AssetError('Related Asset Is Empty!');

// Float math leaves noise in sums (0.1 + 0.2); keep the asset's decimals only
num _roundAssetSize(num value) => jsNum(double.parse(value.toStringAsFixed(assetSizeDecimals)));

int _now() => DateTime.now().millisecondsSinceEpoch;

List<Rec> _records(dynamic response) =>
    [for (final r in response as List) Map<String, dynamic>.from(r as Map)];

/// What a buy (+) or sell (-) adds to its asset's count.
num _sizeChange(Rec transaction) =>
    (transaction['type'] == 'buy' ? 1 : -1) * assetNumber(transaction['size']);

final assetsProvider = NotifierProvider<AssetsNotifier, AssetsState>(AssetsNotifier.new);

class AssetsNotifier extends Notifier<AssetsState> {
  @override
  AssetsState build() => AssetsState.initial();

  // ------------------------------------------------------------ the rates
  Future<void> getLocalAssetsValue() async {
    final globalAssets = await idbGetAssetsValueList();
    final customAssets = await idbGetCustomAssetsValueList();
    _setAssetsValue(globalAssets, customAssets);
    await loadUserFavorites();
  }

  void _setAssetsValue(List<Rec> globalAssets, List<Rec> customAssets) {
    if (!ref.mounted) return;
    state = state.copyWith(assetsValue: [
      for (final a in [...globalAssets, ...customAssets])
        if (a['isDeleted'] != true) a,
    ]);
  }

  Future<void> getLatestAssetsValueFromServer({bool showErrorNotification = true}) async {
    final rates = _records(await assets_service.getAssetsValue(showErrorNotification: showErrorNotification));
    await idbPutMany('assets-value', rates);

    // Combine global and custom asset values
    await getLocalAssetsValue();
    if (!ref.mounted) return;
    final now = DateTime.now();
    state = state.copyWith(currencyLastPrice: now);
    localStorage.setItem('currencyLastSync', '$now');
  }

  Future<void> loadLocalAssetValues() async {
    final globalAssets = await idbGetAssetsValueList();
    final customAssets = await idbGetCustomAssetsValueList();
    if (globalAssets.isEmpty) return;
    _setAssetsValue(globalAssets, customAssets);
    await loadUserFavorites();
  }

  Future<void> getAssetsValue({bool showErrorNotification = true}) async {
    await loadLocalAssetValues();
    // Offline, the cached values loaded above are kept
    try {
      await getLatestAssetsValueFromServer(showErrorNotification: showErrorNotification);
    } catch (error) {
      debugPrint('$error');
    }
  }

  // ------------------------------------------------------------ the server
  Future<T> _server<T>(Future<T> Function() request) async {
    try {
      return await request();
    } catch (error) {
      debugPrint('Server sync failed: $error');
      rethrow;
    }
  }

  Future<List<Rec>> getServerCustomAssetsValue() =>
      _server(() async => _records(await assets_service.getServerCustomAssetsValue()));

  Future<dynamic> insertManyCustomAssetsIntoServer(List<Rec> customAssets) =>
      _server(() => assets_service.insertManyCustomAssetsIntoServer(customAssets));

  Future<List<Rec>> getServerAssets() => _server(() async => _records(await assets_service.getServerAssets()));

  Future<dynamic> insertManyAssetsIntoServer(List<Rec> assets) =>
      _server(() => assets_service.insertManyAssetsIntoServer(assets));

  Future<List<Rec>> getServerAssetTransactions() =>
      _server(() async => _records(await assets_service.getServerAssetTransactions()));

  Future<dynamic> insertManyAssetTransactionsIntoServer(List<Rec> transactions) =>
      _server(() => assets_service.insertManyAssetTransactionsIntoServer(transactions));

  // ------------------------------------------------------------ loading
  Future<void> getAssets() async {
    try {
      final assets = await idbGetPopulatedAssets();
      if (!ref.mounted) return;
      state = state.copyWith(myAssets: [for (final a in assets) if (a['isDeleted'] != true) a]);
    } catch (_) {
      toast.error('دریافت دارایی‌ها از indexDB با مشکل مواجه شد.');
      rethrow;
    }
  }

  Future<void> getAssetTransactions() async {
    try {
      final transactions = await idbGetAssetTransactions();
      if (!ref.mounted) return;
      state = state.copyWith(assetTransactions: [for (final t in transactions) if (t['isDeleted'] != true) t]);
    } catch (_) {
      toast.error('دریافت تراکنش‌های دارایی از indexDB با مشکل مواجه شد.');
      rethrow;
    }
  }

  // ------------------------------------------------------------ buys and sells
  void _validate(void Function() validate) {
    try {
      validate();
    } on SchemaValidationError catch (error) {
      toast.error(error.message);
      rethrow;
    }
  }

  Never _askForPremium() {
    eventBus.publish(AppEvents.premiumPurchase, 'asset');
    throw const PremiumPurchaseError();
  }

  /// The stored asset (not populated) of this rate.
  Rec? _assetOf(List<Rec> assets, Object? key) =>
      assets.where((a) => a['isDeleted'] != true && a['key'] == key).firstOrNull;

  Future<void> _saveCount(Rec asset, num count) async {
    await idbUpdateAsset({...asset, 'count': _roundAssetSize(count), 'lastModified': _now()});
    await getAssets();
  }

  Future<void> addAssetTransaction(Rec assetTransaction) async {
    final validTransaction = <String, dynamic>{
      ...assetTransaction,
      'id': ObjectId().toHexString(),
      'user': ref.read(userProvider).get<String>('id'),
      'lastModified': _now(),
      'createdAt': jsIsoString(),
    };
    _validate(() => validateAssetTransaction(validTransaction));

    await putAsset(validTransaction);
    try {
      await idbStoreAssetTransaction(validTransaction);
      await getAssetTransactions();
    } catch (error) {
      toast.error('$error');
      rethrow;
    }
  }

  /// Moves the asset's count by a new buy or sell; the first buy adds it.
  Future<void> putAsset(Rec assetTransaction) async {
    final key = assetTransaction['assetValueKey'];
    final assets = await idbGetAssets();
    var relatedAsset = _assetOf(assets, key);

    if (assetTransaction['type'] == 'sell' &&
        (relatedAsset == null || assetNumber(relatedAsset['count']) < assetNumber(assetTransaction['size']))) {
      throw _notEnoughToSell;
    }

    final isPremium = await isPremiumUser();
    final createdAssets = assets.where((a) => a['isDeleted'] != true).length;
    if (relatedAsset == null) {
      if (!isPremium && createdAssets >= 2) _askForPremium();
      relatedAsset = _newAsset(key);
    } else if (!isPremium && createdAssets > 2 && !jsTruthy(relatedAsset['isActive'])) {
      _askForPremium();
    }

    await _saveCount(relatedAsset, assetNumber(relatedAsset['count']) + _sizeChange(assetTransaction));
  }

  /// addAsset: a new asset's record, at the end of the custom order.
  Rec _newAsset(Object? assetValueKey) {
    final asset = <String, dynamic>{
      'title': '',
      'key': assetValueKey,
      'count': 0,
      'isDeleted': false,
      'id': ObjectId().toHexString(),
      'lastModified': _now(),
      'index': state.myAssets.length,
    };
    _validate(() => validateAsset(asset));
    if (state.myAssets.any((a) => a['key'] == asset['key'] && a['title'] == asset['title'])) {
      const message = 'قبلا از این دارایی ثبت کردی، میتونی به همون دارایی اضافه کنی.';
      toast.error(message);
      throw const AssetError(message);
    }
    return asset;
  }

  Future<void> editAssetTransaction(Rec updatedTransaction, Rec oldTransaction) async {
    final validTransaction = <String, dynamic>{...updatedTransaction, 'lastModified': _now()};
    _validate(() => validateAssetTransaction(validTransaction));

    await _updateAssetOnEditTransaction(validTransaction, oldTransaction);
    await idbUpdateAssetTransaction(validTransaction);
    await getAssetTransactions();
  }

  Future<void> _updateAssetOnEditTransaction(Rec updated, Rec old) async {
    final changes = [
      for (final field in ['description', 'date', 'size', 'type'])
        if (updated[field] != old[field]) field,
    ];
    // asset needs no changes
    if (changes.isNotEmpty && !changes.contains('size') && !changes.contains('type')) return;

    final asset = _assetOf(await idbGetAssets(), updated['assetValueKey']);
    if (asset == null) throw _relatedAssetIsEmpty;

    final count = _roundAssetSize(assetNumber(asset['count']) - _sizeChange(old) + _sizeChange(updated));
    if (count < 0) throw _notEnoughToSell;
    await _saveCount(asset, count);
  }

  Future<void> deleteAssetTransaction(Rec assetTransaction) async {
    final asset = _assetOf(await idbGetAssets(), assetTransaction['assetValueKey']);
    if (asset == null) throw _relatedAssetIsEmpty;
    await _saveCount(asset, assetNumber(asset['count']) - _sizeChange(assetTransaction));

    await idbUpdateAssetTransaction({...assetTransaction, 'isDeleted': true, 'lastModified': _now()});
    await getAssetTransactions();
  }

  // ------------------------------------------------------------ the user's own rates
  Future<void> createCustomAssetValue(Rec assetValue) async {
    if (!await isPremiumUser()) _askForPremium();

    final newAssetValue = <String, dynamic>{
      ...assetValue,
      'isDeleted': false,
      'user': ref.read(userProvider).get<String>('id'),
      'key': 'CUSTOM-${ObjectId().toHexString()}',
      'lastModified': _now(),
      'lastPriceUpdate': _now(),
    };
    _validate(() => validateCustomAssetValue(newAssetValue));

    await idbPutCustomAssetValue(newAssetValue);
    state = state.copyWith(assetsValue: [...state.assetsValue, newAssetValue]);
  }

  Future<void> editCustomAssetValue(Rec assetValue) async {
    if (!await isPremiumUser()) _askForPremium();

    final updated = <String, dynamic>{
      ...assetValue,
      'user': ref.read(userProvider).get<String>('id'),
      'lastModified': _now(),
      'lastPriceUpdate': _now(),
    };
    _validate(() => validateCustomAssetValue(updated));

    await idbPutCustomAssetValue(updated);
    state = state.copyWith(assetsValue: [
      for (final value in state.assetsValue) value['key'] == updated['key'] ? updated : value,
    ]);
    await getAssets();
  }

  /// Deletes the asset made of it too, with its buys and sells.
  Future<void> deleteCustomAssetValue(Rec assetValue) async {
    final key = assetValue['key'];
    await idbPutCustomAssetValue({
      ...assetValue,
      'user': ref.read(userProvider).get<String>('id'),
      'isDeleted': true,
      'lastModified': _now(),
    });
    state = state.copyWith(assetsValue: [for (final value in state.assetsValue) if (value['key'] != key) value]);

    final relatedAsset = _assetOf(await idbGetAssets(), key);
    if (relatedAsset != null) await deleteAsset(relatedAsset);
  }

  // ------------------------------------------------------------ the assets
  Future<void> deleteAsset(Rec asset) async {
    // remove all its transactions
    final transactions = await idbGetAssetTransactions();
    await idbPutMany('asset-transactions', [
      for (final transaction in transactions)
        if (transaction['assetValueKey'] == asset['key']) {...transaction, 'isDeleted': true},
    ]);

    await idbUpdateAsset({...asset, 'lastModified': _now(), 'isDeleted': true});
    await getAssets();
  }

  void setSortMode(String mode) {
    state = state.copyWith(sortMode: mode);
    _storeMode(ASSET_SORT_MODE_KEY, mode);
  }

  void _storeMode(String key, String mode) {
    try {
      localStorage.setItem(key, mode);
    } catch (_) {
      // Storage unavailable: the choice lasts until the app restarts
    }
  }

  /// Saves the assets' order as their indexes; only the moved assets are
  /// saved, with a new lastModified so the order syncs to the server
  Future<void> reorderAssets(List<Rec> assets) async {
    final indexById = {for (final (index, asset) in assets.indexed) asset['id']: index};
    final movedById = {
      for (final asset in state.myAssets)
        if (indexById.containsKey(asset['id']) && asset['index'] != indexById[asset['id']])
          asset['id']: <String, dynamic>{...asset, 'index': indexById[asset['id']], 'lastModified': _now()},
    };
    if (movedById.isEmpty) return;

    try {
      await idbPutMany('assets', [...movedById.values]);
      state = state.copyWith(myAssets: [for (final asset in state.myAssets) movedById[asset['id']] ?? asset]);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'reorderAssets'});
      rethrow;
    }
  }

  /// The assets kept usable once the premium plan ended.
  Future<void> setActiveAssets(List<Object?> assetsIds) async {
    final updated = [
      for (final asset in state.myAssets)
        <String, dynamic>{...asset, 'isActive': assetsIds.contains(asset['id']), 'lastModified': _now()},
    ];
    await idbPutMany('assets', updated);
    state = state.copyWith(myAssets: updated);

    // Mark that user has completed asset selection
    ref.read(userProvider.notifier).patch({'hasCompletedAssetSelection': true});
  }

  // ------------------------------------------------------------ the favorite rates
  Future<void> loadUserFavorites() async {
    try {
      final keys = (await idbGetAssetValueByKey('user_favorites'))?['favoriteKeys'];
      if (!ref.mounted) return;
      if (keys is List) state = state.copyWith(favoriteAssetsValue: [for (final key in keys) '$key']);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Error loading user favorites'});
      state = state.copyWith(favoriteAssetsValue: const []);
    }
  }

  Future<void> updateAssetFavorite(String assetKey, bool isFavorite) async {
    try {
      final others = [for (final key in state.favoriteAssetsValue) if (key != assetKey) key];
      if (!isFavorite) {
        state = state.copyWith(favoriteAssetsValue: others);
      } else if (!state.favoriteAssetsValue.contains(assetKey)) {
        state = state.copyWith(favoriteAssetsValue: [...others, assetKey]);
      }
      await saveFavorites();
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Error updating asset favorite status'});
      rethrow;
    }
  }

  // the favorites' keys, in their order, are the favorites' own order
  Future<void> saveFavorites() => idbPutAssetValue({
        'key': 'user_favorites',
        'favoriteKeys': [...state.favoriteAssetsValue],
        'lastModified': _now(),
      });

  /// The favorites dragged into this order of keys
  Future<void> reorderFavorites(List<String> keys) async {
    state = state.copyWith(favoriteAssetsValue: [...keys]);
    try {
      await saveFavorites();
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Error reordering favorite assets'});
    }
  }

  void setFavoriteSortMode(String mode) {
    state = state.copyWith(favoriteSortMode: mode);
    _storeMode(FAVORITE_SORT_MODE_KEY, mode);
  }
}
