// Port of stores/resource/actions.js (Pinia store `resource`, client 1.24.7).
// Same action names, toasts and thrown errors.
//
// Balances are derived (modules/balance-ledger): a new wallet's
// openingBalance is its typed balance; editResource never changes the stored
// balance (a corrected one is recorded as an adjustment transaction).
//
// Hooks, set in app.dart:
// - [ResourceNotifier.onResourcesChanged] =
//   smsReaderService.updateTrackedNumbersFromResources (Phase 13)
// - [ResourceNotifier.onWalletDeleted] =
//   draftTransactionsStore.reconcileDraftResources (Phase 13)
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../composables/use_main_currency.dart';
import '../../constants/resource_sort.dart';
import '../../index_db/simple_stores.dart';
import '../../libs/object_id.dart';
import '../../modules/balance_ledger/balance_ledger.dart' show roundBalance;
import '../../modules/event_bus/event_bus.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../plugins/toast/toast.dart';
import '../../schemas/resource_schema.dart';
import '../../services/reminder_scheduler.dart';
import '../../services/resource_service.dart' as resource_service;
import '../../utilities/bank_logo_utilities.dart';
import '../../utilities/credit_bill_utilities.dart' show getOpeningDebt;
import '../../utilities/credit_wallet_utilities.dart' show isCreditWallet;
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/error_reporter.dart';
import '../../utilities/is_premium_user_utilities.dart';
import '../../utilities/js_values.dart';
import '../reminder/reminder_notifier.dart';
import '../user/user_notifier.dart';
import 'resource_state.dart';

export 'resource_state.dart';

final resourceProvider = NotifierProvider<ResourceNotifier, ResourceState>(ResourceNotifier.new);

/// getters.js `sortedResources`.
final sortedResourcesProvider = Provider<List<Rec>>((ref) {
  final state = ref.watch(resourceProvider);
  final mainCurrency = ref.watch(mainCurrencyProvider);
  return state.sortedResources(mainCurrency.convertToMainCurrency);
});

/// getters.js `creditWallets`. Their statements are `creditStatementsProvider`
/// in the transaction store.
final creditWalletsProvider = Provider<List<Rec>>((ref) => ref.watch(resourceProvider).creditWallets);

/// getters.js `selectedResource`.
final selectedResourceProvider = Provider<Rec?>((ref) {
  final id = ref.watch(resourceProvider.select((s) => s.selectedResourceId));
  for (final r in [...ref.watch(sortedResourcesProvider), ...ref.watch(creditWalletsProvider)]) {
    if (r['id'] == id) return r;
  }
  return null;
});

/// getters.js `totalBalance`: Σ currentBalance per currency.
final totalBalanceProvider =
    Provider<Map<Object?, num>>((ref) => ResourceState.totalBalanceOf(ref.watch(sortedResourcesProvider)));

/// getters.js `currencyGroups`.
final currencyGroupsProvider = Provider<List<({Object? currency, int count})>>(
    (ref) => ResourceState.currencyGroupsOf(
        ref.watch(sortedResourcesProvider), ref.watch(mainCurrencyProvider).mainUnitOf));

// getters.js `selectedResourceTransactions` is
// `selectedResourceTransactionsProvider` in the transaction store.

// Ids of bank wallets already switched to their bank logo on this device
const String _bankLogoMigratedKey = 'bank-logo-migrated-resource-ids';

Set<String> _readBankLogoMigratedIds() {
  try {
    final raw = localStorage.getItem(_bankLogoMigratedKey);
    // new Set(JSON.parse(null)) is an empty set
    if (raw == null) return <String>{};
    return {for (final id in jsonDecode(raw) as List) '$id'};
  } catch (_) {
    return <String>{};
  }
}

void _writeBankLogoMigratedIds(Set<String> ids) {
  try {
    localStorage.setItem(_bankLogoMigratedKey, jsonEncode(ids.toList()));
  } catch (_) {
    // Storage unavailable: the migration just runs again next time
  }
}

/// JS `Number(removeCommas(value))`: undefined → NaN, null → 0.
num _numberOfTyped(Object? value, {bool isUndefined = false}) {
  if (isUndefined) return double.nan;
  return jsNum(jsNumber(removeCommas(value)));
}

/// An edited credit wallet's balances: what was owed when it was added is part
/// of its form, so its opening balance follows it, and the balance moves with
/// it.
Rec _creditBalances(Object? credit, Rec stored) {
  num balanceOf(String key) => jsNumber(jsTruthy(stored[key]) ? stored[key] : 0);
  final openingBalance = roundBalance(0 - getOpeningDebt(credit));
  final change = openingBalance - balanceOf('openingBalance');
  return {'openingBalance': openingBalance, 'currentBalance': roundBalance(balanceOf('currentBalance') + change)};
}

class ResourceNotifier extends Notifier<ResourceState> {
  /// smsReaderService.updateTrackedNumbersFromResources(allResources).
  static Future<void> Function(List<Rec> allResources)? onResourcesChanged;

  /// draftTransactionsStore.reconcileDraftResources(): pending SMS drafts of
  /// a deleted wallet must not stay attached to it.
  static Future<void> Function()? onWalletDeleted;

  @override
  ResourceState build() => ResourceState(sortMode: readStoredSortMode());

  Future<void> _updateTrackedNumbers() async => onResourcesChanged?.call(state.allResources);

  void setSortMode(String mode) {
    state = state.copyWith(sortMode: mode);
    try {
      localStorage.setItem(RESOURCE_SORT_MODE_KEY, mode);
    } catch (_) {
      // Storage unavailable: the choice lasts until the app restarts
    }
  }

  /// null when the request failed (the JS returned undefined).
  Future<List<Rec>?> getServerResourceList() async {
    try {
      final res = await resource_service.getResourceList();
      return [for (final r in (res as List? ?? const [])) Map<String, dynamic>.from(r as Map)];
    } catch (error) {
      debugPrint('Failed to fetch resources from server: $error');
      return null;
    }
  }

  Future<dynamic> insertManyResourceIntoServer(List<Rec> resources) async {
    try {
      return await resource_service.insertManyResourceIntoServer(resources);
    } catch (error) {
      debugPrint('Failed to fetch resources from server: $error');
      return null;
    }
  }

  Future<void> getResourceList() async {
    try {
      await getAllResources();
      state = state.copyWith(
        resourceList: state.allResources.where((r) => r['isDeleted'] != true).toList(),
      );
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Failed to fetch resources from indexDB'});
    }
  }

  Future<void> getAllResources() async {
    try {
      state = state.copyWith(allResources: await idbGetResources());
      await _updateTrackedNumbers();
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Failed to fetch resources from indexDB'});
    }

    await migrateBankResources();
  }

  /// Brings bank wallets made before bankKey and bank logos up to date:
  /// - bankKey: filled from the card number whenever it's missing. This is
  ///   data (used by SMS parsing), so it's always kept in sync.
  /// - icon/color: switched to the bank logo once per device, so an icon the
  ///   user changes afterwards is left alone.
  ///
  /// Runs on every load, so wallets that arrive later via sync, or get a card
  /// number later, are covered too.
  Future<void> migrateBankResources() async {
    final logoAppliedIds = _readBankLogoMigratedIds();
    final bankResources =
        state.allResources.where((r) => r['type'] == 'bank' && r['isDeleted'] != true).toList();

    for (final resource in bankResources) {
      final bank = findBankByKey(resource['bankKey']) ?? findBankByCardNumber(resource['cardNumber']);
      // Unknown bank: check again on a later load
      if (bank == null) continue;

      final updates = <String, dynamic>{};
      if (!jsTruthy(resource['bankKey'])) updates['bankKey'] = bank['key'];

      // Banks without a logo file keep the wallet's own icon
      final icon = getBankLogoIcon(bank);
      final shouldApplyLogo = icon.isNotEmpty && !logoAppliedIds.contains(resource['id']);
      if (shouldApplyLogo && (resource['icon'] != icon || resource['color'] != bankLogoColor)) {
        updates['icon'] = icon;
        updates['color'] = bankLogoColor;
      }

      if (updates.isNotEmpty) {
        // a stale balance here is harmless: editResource keeps the stored one
        final upgraded = {...resource, ...updates};
        try {
          // Validate first: editResource shows a toast for invalid data, and
          // this runs in the background. Invalid wallets are retried later.
          if (!isValidResource(upgraded)) continue;
          await editResource(upgraded);
        } catch (error, stack) {
          reportError(error, stackTrace: stack, context: {'where': 'Failed to update a bank wallet from its bank'});
          continue;
        }
      }

      if (shouldApplyLogo) logoAppliedIds.add('${resource['id']}');
    }

    _writeBankLogoMigratedIds(logoAppliedIds);
  }

  Future<void> createResource(Rec resource) async {
    final resources = await idbGetResources();

    final isPremium = await isPremiumUser();
    if (!isPremium) {
      if (resources.where((r) => r['isDeleted'] != true).length >= 2) {
        eventBus.publish(AppEvents.premiumPurchase, 'resource');
        throw const PremiumPurchaseError();
      }
    }

    final userId = ref.read(userProvider).get<String>('id');
    final id = ObjectId();

    final lastIndex = state.resourceList.length;
    final typedBalance =
        _numberOfTyped(resource['currentBalance'], isUndefined: !resource.containsKey('currentBalance'));

    final validResource = <String, dynamic>{
      ...resource,
      'id': id.toHexString(),
      'user': userId,
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'index': lastIndex,
      'currentBalance': typedBalance,
      // a new wallet has no transactions yet, see modules/balance-ledger
      'openingBalance': typedBalance,
    };

    try {
      validateResource(validResource);
    } on SchemaValidationError catch (error) {
      toast.error(error.message);
      rethrow;
    }

    await idbStoreResource(validResource);
    state = state.copyWith(
      resourceList: [...state.resourceList, validResource],
      allResources: [...state.allResources, validResource],
    );
    await _updateTrackedNumbers();
  }

  /// The balance is derived from transactions and never edited here: the
  /// stored balance is kept, whatever the given (possibly stale) copy holds.
  /// A corrected balance is recorded with addBalanceAdjustment instead.
  Future<void> editResource(Rec resource) async {
    final storedResource = await idbGetResourceById(resource['id'] as String?);
    final smsPhoneNumbers = resource['smsPhoneNumbers'];
    final storedBalance = storedResource?['currentBalance'];
    final validResource = <String, dynamic>{
      ...resource,
      'smsPhoneNumbers': smsPhoneNumbers is List ? [...smsPhoneNumbers] : <Object?>[],
      // Number(stored?.currentBalance ?? removeCommas(resource.currentBalance))
      'currentBalance': storedBalance != null
          ? jsNum(jsNumber(storedBalance))
          : _numberOfTyped(resource['currentBalance'], isUndefined: !resource.containsKey('currentBalance')),
      'openingBalance': storedResource != null ? storedResource['openingBalance'] : resource['openingBalance'],
      if (storedResource != null && isCreditWallet(resource)) ..._creditBalances(resource['credit'], storedResource),
      'lastModified': DateTime.now().millisecondsSinceEpoch,
    };
    try {
      validateResource(validResource);
    } on SchemaValidationError catch (error) {
      toast.error(error.message);
      rethrow;
    }

    await idbUpdateResource(validResource);
    Rec replace(Rec r) => r['id'] != validResource['id'] ? r : validResource;
    state = state.copyWith(
      resourceList: state.resourceList.map(replace).toList(),
      allResources: state.allResources.isNotEmpty ? state.allResources.map(replace).toList() : null,
    );
    await _updateTrackedNumbers();
    // a new settlement day or name changes its reminders
    if (isCreditWallet(validResource)) unawaited(rescheduleReminders());
  }

  Future<void> deleteResource(Rec resource) async {
    final resourceId = resource['id'];
    final isContactResource = resource['type'] == 'contact' ||
        jsTruthy(resource['phone']) ||
        jsTruthy(resource['sharedTransactionIds']);

    if (isContactResource) {
      await idbDeleteResource('$resourceId');
      state = state.copyWith(
        resourceList: state.resourceList.where((item) => item['id'] != resourceId).toList(),
        allResources: state.allResources.isNotEmpty
            ? state.allResources.where((item) => item['id'] != resourceId).toList()
            : null,
      );
      await _updateTrackedNumbers();
      return;
    }

    final smsPhoneNumbers = resource['smsPhoneNumbers'];
    final updatedResource = <String, dynamic>{
      ...resource,
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'smsPhoneNumbers': smsPhoneNumbers is List ? [...smsPhoneNumbers] : <Object?>[],
      'isDeleted': true,
    };
    await idbUpdateResource(updatedResource);
    state = state.copyWith(
      resourceList: state.resourceList.where((r) => r['id'] != resourceId).toList(),
      allResources: state.allResources.isNotEmpty
          ? [
              for (final item in state.allResources)
                item['id'] != resourceId ? item : {...item, 'isDeleted': true},
            ]
          : null,
    );
    await _updateTrackedNumbers();
    // its reminders go with it; that reschedules too
    if (isCreditWallet(resource)) {
      await ref.read(reminderProvider.notifier).deleteTargetReminders({'type': 'credit', 'id': resourceId});
    }
    // Pending SMS drafts of this wallet must not stay attached to it
    await onWalletDeleted?.call();
  }

  void selectResourceById(String resourceId) {
    // pages clear the pick just after they close, maybe with the whole app
    if (!ref.mounted) return;
    state = state.copyWith(selectedResourceId: resourceId);
  }
}
