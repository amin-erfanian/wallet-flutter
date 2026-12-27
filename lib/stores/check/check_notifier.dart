// Port of stores/check/{state,getters,actions}.js (Pinia store `check`).
// Same action names, toasts and thrown errors. The store lists populated
// checks (the bank and the contacts as records); they are stored with the
// bank's key and the contacts' ids. Checks are kept when deleted (marked
// isDeleted) so the deletion syncs.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/check.dart';
import '../../index_db/checks.dart';
import '../../index_db/transactions.dart' show idbGetPopulatedTransaction, idbGetTransactionById;
import '../../libs/object_id.dart';
import '../../modules/event_bus/event_bus.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../plugins/toast/toast.dart';
import '../../schemas/check_schema.dart';
import '../../services/check_service.dart' as check_service;
import '../../services/reminder_scheduler.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/due_sort_utilities.dart';
import '../../utilities/error_reporter.dart';
import '../../utilities/is_premium_user_utilities.dart';
import '../../utilities/jalaali_calculations.dart';
import '../../utilities/js_values.dart';
import '../reminder/reminder_notifier.dart';
import '../transaction/transaction_notifier.dart';
import '../user/user_notifier.dart';

export '../../utilities/rec.dart';

String readStoredCheckSortMode() {
  try {
    final stored = localStorage.getItem(CHECK_SORT_MODE_KEY);
    if (CHECK_SORT_MODES.values.contains(stored)) return stored!;
  } catch (_) {
    // Storage unavailable: the default order
  }
  return CHECK_SORT_MODES['NEAREST']!;
}

num _amountOf(Rec check) {
  final n = jsNumber(removeCommas(check['amount']));
  return n.isNaN ? 0 : n;
}

int _byAmountAsc(Rec a, Rec b) => compareNumbers(_amountOf(a), _amountOf(b));

final Map<String, RecCompare> _comparers = {
  'nearest': compareBy([byDueAsc, byCreationDesc]),
  'farthest': compareBy([(a, b) => byDueAsc(b, a), byCreationDesc]),
  'highest-amount': compareBy([(a, b) => _byAmountAsc(b, a), byDueAsc]),
  'lowest-amount': compareBy([_byAmountAsc, byDueAsc]),
  'created': byCreationDesc,
  'manual': compareBy([byIndexAsc, byCreationDesc]),
};

/// The checks page's filters: the type tab, and the filter sheet's.
class CheckFilters {
  const CheckFilters({
    this.type = 'all',
    this.banks = const [],
    this.contacts = const [],
    this.statuses = const [],
    this.showArchived = false,
  });

  /// all, expense or income
  final String type;
  final List<Rec> banks;
  final List<Rec> contacts;
  final List<String> statuses;
  final bool showArchived;

  /// Whether the filter sheet has something applied (not the type tab).
  bool get isActive => banks.isNotEmpty || contacts.isNotEmpty || statuses.isNotEmpty || showArchived;

  /// Only the type tab left.
  CheckFilters get cleared => CheckFilters(type: type);

  CheckFilters copyWith({
    String? type,
    List<Rec>? banks,
    List<Rec>? contacts,
    List<String>? statuses,
    bool? showArchived,
  }) =>
      CheckFilters(
        type: type ?? this.type,
        banks: banks ?? this.banks,
        contacts: contacts ?? this.contacts,
        statuses: statuses ?? this.statuses,
        showArchived: showArchived ?? this.showArchived,
      );
}

class CheckState {
  const CheckState({this.checks = const [], this.filters = const CheckFilters(), this.sortMode = 'nearest'});

  final List<Rec> checks;
  final CheckFilters filters;

  /// CHECK_SORT_MODES value; a per-device preference, not synced.
  final String sortMode;

  CheckState copyWith({List<Rec>? checks, CheckFilters? filters, String? sortMode}) => CheckState(
        checks: checks ?? this.checks,
        filters: filters ?? this.filters,
        sortMode: sortMode ?? this.sortMode,
      );

  List<Rec> get sortedChecks => sortAlive(checks, byDueAsc);

  /// The checks page's order, by the chosen sort mode
  List<Rec> get orderedChecks => sortAlive(checks, _comparers[sortMode] ?? _comparers['nearest']!);

  /// A check not deleted, or null.
  Rec? checkById(Object? id) => checks.where((c) => c['id'] == id && c['isDeleted'] != true).firstOrNull;
}

final checkProvider = NotifierProvider<CheckNotifier, CheckState>(CheckNotifier.new);

/// A check as it's stored: the bank's key, the contacts' ids, a plain amount.
Rec _toStoredCheck(Rec check) => {
      ...check,
      'amount': jsNum(jsNumber(removeCommas(check['amount']))),
      'bank': (check['bank'] as Map?)?['key'],
      'contacts': [for (final c in (check['contacts'] as List? ?? const [])) (c as Map)['id']],
      'tags': [...(check['tags'] as List? ?? const [])],
    };

class CheckNotifier extends Notifier<CheckState> {
  @override
  CheckState build() => CheckState(sortMode: readStoredCheckSortMode());

  void setFilters(CheckFilters filters) => state = state.copyWith(filters: filters);

  /// After every check's index, so a new check goes at the end of the manual
  /// order
  int nextCheckIndex() => nextIndexOf(state.checks);

  /// Saves a dragged order: each check's index is its place in the list.
  /// Only the ones that moved are saved, with a new lastModified to sync.
  Future<void> reorderChecks(List<Rec> orderedChecks) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final newIndexes = {
      for (final (index, check) in orderedChecks.indexed)
        if (check['index'] != index) check['id']: index,
    };
    if (newIndexes.isEmpty) return;

    await Future.wait([
      for (final check in orderedChecks)
        if (newIndexes.containsKey(check['id']))
          idbUpdateCheck({..._toStoredCheck(check), 'index': newIndexes[check['id']], 'lastModified': now}),
    ]);

    state = state.copyWith(checks: [
      for (final check in state.checks)
        newIndexes.containsKey(check['id'])
            ? {...check, 'index': newIndexes[check['id']], 'lastModified': now}
            : check,
    ]);
  }

  void setSortMode(String mode) {
    state = state.copyWith(sortMode: mode);
    try {
      localStorage.setItem(CHECK_SORT_MODE_KEY, mode);
    } catch (_) {
      // Storage unavailable: the choice lasts until the app restarts
    }
  }

  // The Vue action returns undefined on an error, which fails the sync's
  // diff: rethrown here, with the same result
  Future<List<Rec>> getServerChecks() async {
    try {
      final res = await check_service.getChecks();
      return [for (final r in res as List) Map<String, dynamic>.from(r as Map)];
    } catch (error) {
      debugPrint('Failed to fetch checks from server: $error');
      rethrow;
    }
  }

  Future<dynamic> insertManyChecksIntoServer(List<Rec> checks) async {
    try {
      return await check_service.insertManyChecksIntoServer(checks);
    } catch (error) {
      debugPrint('Failed to send checks to server: $error');
    }
  }

  Future<void> loadChecks() async {
    try {
      final checks = await idbGetPopulatedChecks();
      state = state.copyWith(checks: checks);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Failed to fetch checks from indexDB'});
    }
  }

  void _validate(Rec check) {
    try {
      validateCheck(check);
    } on SchemaValidationError catch (error) {
      toast.error(error.message);
      rethrow;
    }
  }

  Future<Rec> createCheck(Rec check) async {
    final checks = await idbGetChecks();

    final isPremium = await isPremiumUser();
    if (!isPremium && checks.where((c) => c['isDeleted'] != true && !jsTruthy(c['isArchived'])).length >= 2) {
      eventBus.publish(AppEvents.premiumPurchase, 'check');
      throw const PremiumPurchaseError();
    }

    final validCheck = <String, dynamic>{
      ..._toStoredCheck(check),
      'id': ObjectId().toHexString(),
      'user': ref.read(userProvider).get<String>('id'),
      'statusChangedAt': getCurrentJalaaliDateTime(),
      'transactionId': null,
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'isDeleted': false,
      'isArchived': false,
      'index': nextCheckIndex(),
    };
    _validate(validCheck);

    await idbStoreCheck(validCheck);
    await loadChecks();
    // its id, for the reminders saved with it
    return validCheck;
  }

  /// Saves the check. A new status gets today as its date. Leaving
  /// خوابیده در بانک / وصول شده deletes the related transaction (the wallet
  /// gets the amount back), so ask the user first.
  Future<void> editCheck(Rec check) async {
    final previous = state.checks.where((c) => c['id'] == check['id']).firstOrNull;
    final isStatusChanged = previous != null && previous['status'] != check['status'];
    final previousTransactionId = previous?['transactionId'];
    final isTransactionLeft =
        jsTruthy(previousTransactionId) && !CHECK_TRANSACTION_STATUSES.contains(check['status']);

    final validCheck = <String, dynamic>{
      ..._toStoredCheck(check),
      'statusChangedAt': isStatusChanged ? getCurrentJalaaliDateTime() : check['statusChangedAt'],
      'transactionId': isTransactionLeft ? null : check['transactionId'],
      'lastModified': DateTime.now().millisecondsSinceEpoch,
    };
    _validate(validCheck);

    await idbUpdateCheck(validCheck);

    if (isTransactionLeft) {
      final transaction = await idbGetTransactionById('$previousTransactionId');
      if (transaction != null && transaction['isDeleted'] != true) {
        // the store deletes it in the shape it lists: wallet and category as maps
        final populated = await idbGetPopulatedTransaction(transaction);
        if (populated != null) await ref.read(transactionProvider.notifier).deleteTransaction(populated);
      }
    }

    await loadChecks();
    // a new due date moves its reminders, a settled check has none
    unawaited(rescheduleReminders());
  }

  /// Records the transaction added for a deposited or collected check
  Future<void> linkCheckTransaction(Object? checkId, String transactionId) async {
    final check = state.checks.where((c) => c['id'] == checkId).firstOrNull;
    if (check == null) throw StateError('Check not found');
    await editCheck({...check, 'transactionId': transactionId});
  }

  Future<void> deleteCheck(Rec check) async {
    final checkId = check['id'];
    await idbUpdateCheck({
      ..._toStoredCheck(check),
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'isDeleted': true,
    });
    state = state.copyWith(checks: [for (final c in state.checks) if (c['id'] != checkId) c]);

    // its reminders go with it; that reschedules too
    await ref.read(reminderProvider.notifier).deleteTargetReminders({'type': 'check', 'id': checkId});
  }
}
