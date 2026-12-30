// Port of stores/transaction (actions/local-actions.js, server-actions.js and
// the getters that don't need the filter store; client 1.24.7).
//
// Balances are never computed here: every write goes through
// idbSaveTransactionWithBalances, which applies the transaction's balance
// effects (see modules/balance_ledger) in the same DB transaction.
//
// Hooks for stores ported later (null until then):
//   [TransactionNotifier.checkForBudgetLimit]  budgets (Phase 8)
//   [TransactionNotifier.refreshContacts]       contacts (Phase 10)
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/adjustment_categories.dart';
import '../../index_db/simple_stores.dart' show idbGetContactById, idbGetResourceById;
import '../../index_db/transactions.dart';
import '../../libs/object_id.dart';
import '../../modules/balance_ledger/balance_ledger.dart'
    show computeNewerEffects, isWalletResource, roundBalance, sortNewestFirst, NewerEffect;
import '../../plugins/toast/toast.dart';
import '../../schemas/transaction_schema.dart';
import '../../services/reminder_scheduler.dart';
import '../../services/transaction_service.dart' as transaction_service;
import '../../utilities/compare_jalaali_date_utilities.dart';
import '../../utilities/credit_bill_utilities.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/error_reporter.dart';
import '../../utilities/get_formatted_date.dart' show jalaaliDateToComparable;
import '../../utilities/jalaali_calculations.dart';
import '../../utilities/js_values.dart';
import '../reminder/reminder_notifier.dart';
import '../resource/resource_notifier.dart';
import '../user/user_notifier.dart';
import 'transaction_state.dart';

export 'transaction_state.dart';

final transactionProvider =
    NotifierProvider<TransactionNotifier, TransactionState>(TransactionNotifier.new);

/// sortedTransactionList: newest first (a sorted copy).
final sortedTransactionListProvider = Provider<List<Rec>>((ref) {
  final list = ref.watch(transactionProvider.select((s) => s.transactionList));
  if (list.isEmpty) return const [];
  return sortNewestFirst(list);
});

/// newerEffectsById: the one pass over every transaction behind
/// [remainingBalanceProvider]. It only depends on the list, so reloading the
/// wallets doesn't redo it.
final newerEffectsProvider = Provider<Map<Object?, NewerEffect>>((ref) {
  final list = ref.watch(transactionProvider.select((s) => s.transactionList));
  if (list.isEmpty) return const {};
  return computeNewerEffects(list);
});

/// remainingBalanceById.
final remainingBalanceProvider = Provider<RemainingBalances>((ref) {
  final allResources = ref.watch(resourceProvider.select((s) => s.allResources));
  final currentBalances = <Object?, num>{
    for (final resource in allResources)
      if (isWalletResource(resource))
        resource['id']: jsNumber(jsTruthy(resource['currentBalance']) ? resource['currentBalance'] : 0),
  };
  return RemainingBalances(currentBalances, ref.watch(newerEffectsProvider));
});

/// firstTransaction: the oldest (by date, then createdAt), or null.
final firstTransactionProvider = Provider<Rec?>((ref) {
  final list = ref.watch(transactionProvider.select((s) => s.transactionList));
  Rec? oldest;
  for (final transaction in list) {
    if (oldest == null) {
      oldest = transaction;
      continue;
    }
    final current = jalaaliDateToComparable(transaction['date']);
    final oldestDate = jalaaliDateToComparable(oldest['date']);
    if (current < oldestDate) {
      oldest = transaction;
    } else if (current == oldestDate && _createdAtLess(transaction['createdAt'], oldest['createdAt'])) {
      oldest = transaction;
    }
  }
  return oldest;
});

// JS `a < b` on createdAt strings (undefined compares false)
bool _createdAtLess(Object? a, Object? b) =>
    a is String && b is String && a.compareTo(b) < 0;

Object? _idOf(Object? value) => value is Map ? value['id'] : null;

// Non-sensitive details attached to balance reports (ids and types only, no
// amounts or balances).
Map<String, dynamic> _balanceReportDetails(Rec transaction) => {
      'transactionId': jsTruthy(transaction['id']) ? transaction['id'] : null,
      'type': jsTruthy(transaction['type']) ? transaction['type'] : null,
      'resourceId': _firstTruthy([_idOf(transaction['resource']), transaction['resource']]),
      'resourceType': jsTruthy(transaction['resourceType']) ? transaction['resourceType'] : null,
      'destinationId': _firstTruthy([_idOf(transaction['destination']), transaction['destination']]),
      'destinationType': jsTruthy(transaction['destinationType']) ? transaction['destinationType'] : null,
      'hasCommission': jsTruthy(transaction['hasCommission']),
      'isDeleted': jsTruthy(transaction['isDeleted']),
    };

Object? _firstTruthy(List<Object?> values) {
  for (final v in values) {
    if (jsTruthy(v)) return v;
  }
  return null;
}

// The one write that changes balances. It's atomic, so a failure leaves the
// transaction and the balances as they were: one report covers every action.
Future<Rec?> _saveWithBalances(Rec transaction, String action) async {
  try {
    return await idbSaveTransactionWithBalances(transaction);
  } catch (error, stack) {
    reportBalanceError(error,
        action: action, stage: 'atomic-write', stackTrace: stack, details: _balanceReportDetails(transaction));
    rethrow;
  }
}

/// getValidTransaction: the stored shape of a (populated) transaction.
Rec getValidTransaction(Rec transaction) {
  final categoryId = _idOf(transaction['category']);
  final amount = transaction['amount'];
  return {
    ...transaction,
    'category': jsTruthy(categoryId) ? categoryId : (transaction['type'] == 'transfer' ? 'transfer' : categoryId),
    'contacts': [...(transaction['contacts'] as List? ?? const [])],
    'tags': [...(transaction['tags'] as List? ?? const [])],
    'resource': _idOf(transaction['resource']),
    'destination': _idOf(transaction['destination']),
    // +removeCommas(amount): +undefined is NaN
    'amount': jsNum(amount == null ? double.nan : jsNumber(removeCommas(amount))),
    'commissionAmount': jsTruthy(transaction['commissionAmount']) ? transaction['commissionAmount'] : '',
    'hasCommission': transaction['hasCommission'],
    // derived when displayed, see remainingBalanceProvider
    'remainingResourceBalance': null,
    'resourceType': jsTruthy(transaction['resourceType']) ? transaction['resourceType'] : 'wallet',
    'destinationType': jsTruthy(transaction['destinationType']) ? transaction['destinationType'] : null,
  };
}

Future<Rec?> _getEntityByType(Object? id, [String type = 'wallet']) async {
  if (!jsTruthy(id)) return null;
  if (type == 'contact') return idbGetContactById('$id');
  return idbGetResourceById('$id');
}

Future<({Rec? entity, String type})> _getEntityWithFallback(Object? id, [String preferredType = 'wallet']) async {
  if (!jsTruthy(id)) return (entity: null, type: preferredType);

  final primary = await _getEntityByType(id, preferredType);
  if (primary != null) return (entity: primary, type: preferredType);

  final fallbackType = preferredType == 'contact' ? 'wallet' : 'contact';
  final fallback = await _getEntityByType(id, fallbackType);
  if (fallback != null) return (entity: fallback, type: fallbackType);

  return (entity: null, type: preferredType);
}

String? _inferEntityType(Object? entity) {
  if (entity is! Map) return null;
  if (entity['type'] == 'contact') return 'contact';
  if (entity['type'] == 'wallet') return 'wallet';
  return jsTruthy(entity['phone']) || jsTruthy(entity['sharedTransactionIds']) ? 'contact' : 'wallet';
}

bool _touchesContact(Rec? transaction) =>
    transaction?['resourceType'] == 'contact' || transaction?['destinationType'] == 'contact';

bool _isZeroCommission(Object? commission) => !jsTruthy(commission) || commission == '0' || commission == '';

void _assertCommission(Rec transaction) {
  if (jsTruthy(transaction['hasCommission']) && _isZeroCommission(transaction['commissionAmount'])) {
    const message = 'کارمزد نمیتواند صفر باشد';
    toast.error(message);
    throw Exception(message);
  }
}

void _validateOrToast(void Function(Rec) validate, Rec transaction) {
  try {
    validate(transaction);
  } on SchemaValidationError catch (error) {
    toast.error(error.message);
    rethrow;
  }
}

/// A message thrown after it was shown as a toast (the JS `new Error(msg)`).
class TransactionError implements Exception {
  const TransactionError(this.message);
  final String message;
  @override
  String toString() => message;
}

Never _toastAndThrow(String message) {
  toast.error(message);
  throw TransactionError(message);
}

/// resource getters.js `selectedResourceTransactions`: the selected wallet's
/// transactions (as source or destination).
final selectedResourceTransactionsProvider = Provider<List<Rec>>((ref) {
  final selected = ref.watch(selectedResourceProvider);
  if (selected == null) return const [];
  Object? idOf(Object? v) => v is Map ? v['id'] : null;
  return ref
      .watch(transactionProvider)
      .transactionList
      .where((t) => idOf(t['resource']) == selected['id'] || idOf(t['destination']) == selected['id'])
      .toList();
});

/// resource getters.js `creditStatements`: each credit wallet's limits left,
/// bills and installments, by its id.
final creditStatementsProvider = Provider<Map<Object?, CreditStatement>>((ref) {
  final wallets = ref.watch(creditWalletsProvider);
  if (wallets.isEmpty) return const {};
  final transactions = ref.watch(transactionProvider.select((s) => s.transactionList));
  return {for (final wallet in wallets) wallet['id']: getCreditStatement(wallet, transactions)};
});

class TransactionNotifier extends Notifier<TransactionState> {
  /// budgetStore.checkForBudgetLimit (Phase 8).
  static void Function(Ref ref, Rec transaction)? checkForBudgetLimit;

  /// useContactsStore().getContacts (Phase 10).
  static Future<void> Function(Ref ref)? refreshContacts;

  @override
  TransactionState build() => const TransactionState();

  String? get _userId => ref.read(userProvider).get<String>('id');

  // A credit wallet's reminders carry its bill's amount, and there are none
  // while nothing is owed: a purchase or a payment changes them
  void _refreshCreditReminders(List<Rec?> transactions) {
    final reminders = ref.read(reminderProvider).reminders;
    if (!reminders.any((r) => (r['target'] as Map?)?['type'] == 'credit')) return;

    final creditIds = {for (final wallet in ref.read(creditWalletsProvider)) wallet['id']};
    bool isOnCredit(Object? side) => creditIds.contains(_idOf(side) ?? side);
    if (transactions.any((t) => isOnCredit(t?['resource']) || isOnCredit(t?['destination']))) {
      unawaited(rescheduleReminders());
    }
  }

  // Reloads the balances shown by the stores after a write
  Future<void> _refreshBalances(List<Rec?> transactions) async {
    await ref.read(resourceProvider.notifier).getResourceList();
    _refreshCreditReminders(transactions);
    if (transactions.any(_touchesContact)) await refreshContacts?.call(ref);
  }

  // ---------- server-actions.js ----------

  Future<dynamic> getServerTransactionList() async {
    try {
      return await transaction_service.getTransactionList();
    } catch (error) {
      debugPrint('Failed to fetch transaction list from server: $error');
      rethrow;
    }
  }

  Future<dynamic> insertManyTransactionsIntoServer(List<Rec> transactions) async {
    try {
      return await transaction_service.insertManyTransactionsIntoServer(transactions);
    } catch (error) {
      debugPrint('Failed to fetch transactions from server: $error');
      return null;
    }
  }

  Future<dynamic> deleteManyTransactionsFromServer(List<Rec> transactions) async {
    try {
      return await transaction_service.deleteManyTransactionsFromServer(transactions);
    } catch (error) {
      debugPrint('Failed to delete transactions from server: $error');
      return null;
    }
  }

  void setFetchingTransaction(bool value) => state = state.copyWith(isFetchingTransaction: value);

  // ---------- local-actions.js ----------

  Future<List<Rec>> importTransactions(List<Rec> transactions) async {
    if (transactions.isEmpty) return const [];

    final imported = <Rec>[];
    for (final transaction in transactions) {
      final commission = transaction['commissionAmount'];
      final validTransaction = <String, dynamic>{
        ...transaction,
        'id': ObjectId().toHexString(),
        'user': _userId,
        'createdAt': jsIsoString(),
        'lastModified': DateTime.now().millisecondsSinceEpoch,
        'category': transaction['type'] == 'transfer' ? 'transfer' : transaction['category'],
        'amount': jsNum(jsNumber(removeCommas(transaction['amount']))),
        'commissionAmount': commission == null ? '' : '$commission',
        'hasCommission': jsTruthy(transaction['hasCommission']),
        // the statement's balance is used for the reconciliation offer, the
        // running balance itself is derived
        'remainingResourceBalance': null,
        'currency': transaction['currency'],
      };
      if (validTransaction['hasCommission'] != true) validTransaction['commissionAmount'] = '';

      _validateOrToast(validateTransaction, validTransaction);
      final populated = await _saveWithBalances(validTransaction, 'importTransactions');
      if (populated != null) imported.add(populated);
    }

    state = state.copyWith(transactionList: [...state.transactionList, ...imported]);
    await _refreshBalances(imported);
    return imported;
  }

  Future<void> getTransactionList() async {
    try {
      state = state.copyWith(isLoading: true);
      final transactions = await idbGetPopulatedTransactions();
      state = state.copyWith(
        transactionList: transactions.where((t) => t['isDeleted'] != true).toList(),
        currentIndex: 0,
        isLoading: false,
      );
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Failed to fetch transaction list from server'});
      rethrow;
    }
  }

  void resetPagination() => state = state.copyWith(currentIndex: 0);

  Future<Rec?> addTransaction(Rec transaction) async {
    final validTransaction = getValidTransaction({
      ...transaction,
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'id': ObjectId().toHexString(),
      'user': _userId,
      'createdAt': jsIsoString(),
    });

    _assertCommission(transaction);
    _validateOrToast(validateTransaction, validTransaction);

    Rec? populated;
    try {
      populated = await _saveWithBalances(validTransaction, 'addTransaction');
    } catch (error) {
      debugPrint('Transaction or resource update failed $error');
      toast.error('ثبت تراکنش با خطا مواجه شد.');
      rethrow;
    }
    state = state.copyWith(transactionList: [...state.transactionList, ?populated]);
    await _refreshBalances([validTransaction]);

    try {
      checkForBudgetLimit?.call(ref, validTransaction);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'Budget notification failed'});
    }

    return populated;
  }

  Future<void> editTransaction(Rec transaction, Rec? oldTransaction) async {
    final sourceType = _inferEntityType(transaction['resource']) ??
        (jsTruthy(transaction['resourceType']) ? '${transaction['resourceType']}' : 'wallet');

    final validTransaction = getValidTransaction({
      ...transaction,
      'resourceType': sourceType,
      'lastModified': DateTime.now().millisecondsSinceEpoch,
    });

    _assertCommission(transaction);
    _validateOrToast(validateTransaction, validTransaction);

    // the stored version is the one reverted, so oldTransaction is only
    // needed to refresh a contact it used to belong to
    final populated = await _saveWithBalances(validTransaction, 'editTransaction');
    await _refreshBalances([validTransaction, oldTransaction]);

    state = state.copyWith(transactionList: [
      for (final t in state.transactionList) t['id'] != populated?['id'] ? t : populated!,
    ]);
  }

  Future<void> deleteTransaction(Rec transaction) async {
    final transactionId = transaction['id'];
    final sourceType = _inferEntityType(transaction['resource']) ??
        (jsTruthy(transaction['resourceType']) ? '${transaction['resourceType']}' : 'wallet');

    final validTransaction = getValidTransaction({
      ...transaction,
      'resourceType': sourceType,
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'isDeleted': true,
    });

    await _saveWithBalances(validTransaction, 'deleteTransaction');
    state = state.copyWith(transactionList: state.transactionList.where((t) => t['id'] != transactionId).toList());
    await _refreshBalances([validTransaction]);

    // a purchase on credit takes its down payment with it
    await deleteDownPayments(transactionId);
  }

  /// The transfers made as this purchase's down payment; one, normally.
  List<Rec> getDownPayments(Object? purchaseId) => [
        for (final t in state.transactionList)
          if (t['credit'] is Map && purchaseId != null && t['credit']['purchaseId'] == purchaseId) t,
      ];

  Future<void> deleteDownPayments(Object? purchaseId) async {
    for (final transfer in getDownPayments(purchaseId)) {
      await deleteTransfer(transfer);
    }
  }

  /// Records a purchase on a credit wallet, and its down payment as a transfer
  /// from [source] into the wallet. Both or neither are kept. The purchase's
  /// credit has the plan (buildPurchasePlan).
  Future<Rec?> addCreditPurchase(Rec purchase, Rec? source) async {
    final saved = await addTransaction(purchase);
    if (saved == null) return null;
    try {
      await _saveDownPayment(saved, source);
    } catch (_) {
      await deleteTransaction(saved);
      rethrow;
    }
    return saved;
  }

  /// Edits an expense that is, or was, a purchase on a credit wallet, along
  /// with its down payment.
  Future<void> editCreditPurchase(Rec purchase, Rec oldPurchase, Rec? source) async {
    await editTransaction(purchase, oldPurchase);

    Object? downPaymentOf(Rec t) => t['credit'] is Map ? t['credit']['downPayment'] : null;
    final downPayment = getDownPayments(purchase['id']).firstOrNull;
    final isSameDownPayment = downPayment != null &&
        downPaymentOf(purchase) == downPaymentOf(oldPurchase) &&
        purchase['date'] == oldPurchase['date'] &&
        _idOf(purchase['resource']) == _idOf(oldPurchase['resource']) &&
        source?['id'] == _idOf(downPayment['resource']);
    // a transfer the user changed by hand stays as it is
    if (!isSameDownPayment) await _saveDownPayment(purchase, source);
  }

  // Makes the purchase's down payment match its plan
  Future<void> _saveDownPayment(Rec purchase, Rec? source) async {
    final credit = purchase['credit'];
    final amount = jsNumber(credit is Map ? credit['downPayment'] : null);
    if (!jsTruthy(amount)) {
      await deleteDownPayments(purchase['id']);
      return;
    }

    final note = '${purchase['description'] ?? ''}'.trim();
    final transfer = <String, dynamic>{
      'type': 'transfer',
      'category': 'transfer',
      'resource': source,
      'resourceType': 'wallet',
      'destination': purchase['resource'],
      'destinationType': 'wallet',
      'currency': purchase['currency'],
      'amount': jsNum(amount),
      'date': purchase['date'],
      'description': ['پیش‌پرداخت', if (note.isNotEmpty) note].join(' '),
      'hasCommission': false,
      'commissionAmount': '',
      'credit': {'purchaseId': purchase['id']},
    };
    final existing = getDownPayments(purchase['id']).firstOrNull;
    if (existing != null) {
      await editTransfer({...existing, ...transfer}, existing);
    } else {
      await makeTransfer(transfer);
    }
  }

  Future<void> editTransfer(Rec transfer, Rec? oldTransfer) async {
    var sourceType = _inferEntityType(transfer['resource']) ??
        (jsTruthy(transfer['resourceType']) ? '${transfer['resourceType']}' : 'wallet');
    var destinationType = _inferEntityType(transfer['destination']) ??
        (jsTruthy(transfer['destinationType']) ? '${transfer['destinationType']}' : 'wallet');
    final sourceLookup =
        await _getEntityWithFallback(_firstTruthy([_idOf(transfer['resource']), transfer['resource']]), sourceType);
    final destinationLookup = await _getEntityWithFallback(
        _firstTruthy([_idOf(transfer['destination']), transfer['destination']]), destinationType);
    final resource = sourceLookup.entity;
    final destination = destinationLookup.entity;
    sourceType = sourceLookup.type;
    destinationType = destinationLookup.type;

    if (resource == null || destination == null) {
      const message = 'مبدا یا مقصد یافت نشد';
      reportBalanceError(const TransactionError(message), action: 'editTransfer', stage: 'resource-not-found', details: {
        'sourceFound': resource != null,
        'destinationFound': destination != null,
        ..._balanceReportDetails(transfer),
      });
      _toastAndThrow(message);
    }

    final validTransfer = getValidTransaction({
      ...transfer,
      'resource': resource,
      'destination': destination,
      'resourceType': sourceType,
      'destinationType': destinationType,
      // follows a changed wallet; between two contacts it stays as picked
      'currency': _firstTruthy([resource['currency'], destination['currency'], transfer['currency']]) ??
          transfer['currency'],
      'lastModified': DateTime.now().millisecondsSinceEpoch,
    });

    _assertCommission(transfer);

    try {
      validateTransfer(validTransfer);
    } on SchemaValidationError catch (error) {
      _toastAndThrow(error.message);
    }
    if (resource['id'] == destination['id']) _toastAndThrow('مبدا و مقصد نمی‌توانند یکی باشند');
    if (sourceType != 'contact' &&
        destinationType != 'contact' &&
        jsTruthy(resource['currency']) &&
        jsTruthy(destination['currency']) &&
        resource['currency'] != destination['currency']) {
      _toastAndThrow('واحد پولی مبدا و مقصد یکی نیست');
    }

    _validateOrToast(validateTransaction, validTransfer);

    final populated = await _saveWithBalances(validTransfer, 'editTransfer');
    await _refreshBalances([validTransfer, oldTransfer]);

    state = state.copyWith(transactionList: [
      for (final t in state.transactionList) t['id'] != populated?['id'] ? t : populated!,
    ]);
  }

  Future<void> deleteTransfer(Rec transfer) async {
    final transactionId = transfer['id'];
    final validTransfer = getValidTransaction({
      ...transfer,
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'isDeleted': true,
    });

    await _saveWithBalances(validTransfer, 'deleteTransfer');
    state = state.copyWith(transactionList: state.transactionList.where((t) => t['id'] != transactionId).toList());
    await _refreshBalances([validTransfer]);

    // it may be a purchase on credit, deleted from the edit form's transfer tab
    await deleteDownPayments(transactionId);
  }

  Future<Rec?> makeTransfer(Rec transferModel) async {
    final sourceType = jsTruthy(transferModel['resourceType']) ? '${transferModel['resourceType']}' : 'wallet';
    final destinationType =
        jsTruthy(transferModel['destinationType']) ? '${transferModel['destinationType']}' : 'wallet';

    final transferAmount = jsNumber(removeCommas(transferModel['amount']));
    if (!transferAmount.isFinite || transferAmount <= 0) _toastAndThrow('مبلغ انتقال معتبر نیست');

    Rec? resource;
    Rec? destination;
    try {
      resource = await _getEntityByType(_idOf(transferModel['resource']), sourceType);
      destination = await _getEntityByType(_idOf(transferModel['destination']), destinationType);
    } catch (error, stack) {
      reportBalanceError(error,
          action: 'makeTransfer', stage: 'read-resource', stackTrace: stack, details: _balanceReportDetails(transferModel));
      rethrow;
    }

    if (resource == null || destination == null) {
      const message = 'مبدا یا مقصد یافت نشد';
      reportBalanceError(const TransactionError(message), action: 'makeTransfer', stage: 'resource-not-found', details: {
        'sourceFound': resource != null,
        'destinationFound': destination != null,
        ..._balanceReportDetails(transferModel),
      });
      _toastAndThrow(message);
    }

    if (sourceType != 'contact' &&
        jsTruthy(transferModel['hasCommission']) &&
        jsTruthy(transferModel['commissionAmount'])) {
      final commissionAmount = jsNumber(removeCommas(transferModel['commissionAmount']));
      if (!commissionAmount.isFinite || commissionAmount < 0) _toastAndThrow('کارمزد معتبر نیست');
    }

    // A wallet side's currency (contacts have none), else the one picked for
    // a transfer between two contacts. Without one it moves no balance.
    final transferCurrency = _firstTruthy([resource['currency'], destination['currency'], transferModel['currency']]);
    if (transferCurrency == null) _toastAndThrow('واحد پولی انتقال را انتخاب کنید');

    final validTransfer = <String, dynamic>{
      ...transferModel,
      'resource': resource['id'],
      'resourceType': sourceType,
      'destination': destination['id'],
      'destinationType': destinationType,
      'currency': transferCurrency,
      'category': 'transfer',
      'amount': jsNum(transferAmount),
      'commissionAmount': sourceType == 'contact'
          ? ''
          : (jsTruthy(transferModel['commissionAmount']) ? transferModel['commissionAmount'] : ''),
      'hasCommission': sourceType == 'contact' ? false : transferModel['hasCommission'],
      'createdAt': jsIsoString(),
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'id': ObjectId().toHexString(),
      'user': _userId,
      'remainingResourceBalance': null,
    };

    if (sourceType != 'contact' &&
        jsTruthy(validTransfer['hasCommission']) &&
        _isZeroCommission(validTransfer['commissionAmount'])) {
      _toastAndThrow('کارمزد نمیتواند صفر باشد');
    }

    try {
      validateTransfer(validTransfer);
    } on SchemaValidationError catch (error) {
      _toastAndThrow(error.message);
    }
    if (resource['id'] == destination['id']) _toastAndThrow('مبدا و مقصد نمی‌توانند یکی باشند');
    if (jsTruthy(resource['currency']) &&
        jsTruthy(destination['currency']) &&
        resource['currency'] != destination['currency']) {
      _toastAndThrow('واحد پولی مبدا و مقصد یکی نیست');
    }

    Rec? populated;
    try {
      populated = await _saveWithBalances(validTransfer, 'makeTransfer');
    } catch (error) {
      toast.error('ثبت انتقال با خطا مواجه شد.');
      rethrow;
    }
    state = state.copyWith(transactionList: [...state.transactionList, ?populated]);
    await _refreshBalances([validTransfer]);
    return populated;
  }

  /// Records a corrected wallet balance as a مغایرت‌گیری transaction, so the
  /// history before it stays as it was. Pass the wallet's correct balance now
  /// ([balance]), or the [difference] to record on [date].
  /// Returns the transaction, null when nothing differs.
  Future<Rec?> addBalanceAdjustment({
    required String resourceId,
    Object? balance,
    num? difference,
    String? date,
  }) async {
    final resource = await idbGetResourceById(resourceId);
    if (resource == null) throw StateError('Resource not found');

    final current = resource['currentBalance'];
    final amount = roundBalance(difference ??
        jsNumber(removeCommas(balance)) - jsNumber(jsTruthy(current) ? current : 0));
    if (!jsTruthy(amount)) return null;

    final type = amount > 0 ? 'income' : 'expense';
    return addTransaction({
      'type': type,
      'amount': amount.abs(),
      'category': {'id': ADJUSTMENT_CATEGORY_IDS[type]},
      'resource': {'id': resource['id']},
      'resourceType': 'wallet',
      'currency': resource['currency'],
      'date': date ?? getCurrentJalaaliDateTime(),
      'description': ADJUSTMENT_CATEGORY_NAME,
      'hasCommission': false,
      'commissionAmount': '',
    });
  }

  /// [raw]: stored-shape copies with the derived remainingResourceBalance.
  List<Rec> getTransactionsInRange(Map<String, dynamic>? dateRange, {bool raw = true}) {
    if (dateRange == null) throw ArgumentError('no date range provided!');

    final transactions = state.transactionList
        .where((t) =>
            compareJalaaliDates('${t['date']}', '${dateRange['from']}') >= 0 &&
            compareJalaaliDates('${dateRange['to']}', '${t['date']}') >= 0)
        .toList();

    if (!raw) return transactions;
    final remainingBalances = ref.read(remainingBalanceProvider);
    return [
      for (final t in transactions) {...getValidTransaction(t), 'remainingResourceBalance': remainingBalances.get(t['id'])},
    ];
  }

  void updateTransactionsOnCategoryEdition(Rec category) {
    state = state.copyWith(transactionList: [
      for (final transaction in state.transactionList)
        _idOf(transaction['category']) != category['id'] ? transaction : {...transaction, 'category': category},
    ]);
  }
}
