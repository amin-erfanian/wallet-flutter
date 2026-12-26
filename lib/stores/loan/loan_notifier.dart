// Port of stores/loan/{state,getters,actions}.js (Pinia store `loan`, client
// 2.0). Same action names, toasts and thrown errors. Loans are kept when
// deleted (marked isDeleted) so the deletion syncs. Every change to what's
// due reschedules the reminders.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/loan.dart';
import '../../index_db/loans.dart';
import '../../index_db/simple_stores.dart' show Rec;
import '../../index_db/transactions.dart' show idbGetPopulatedTransaction, idbGetTransactionById;
import '../../libs/object_id.dart';
import '../../modules/event_bus/event_bus.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../plugins/toast/toast.dart';
import '../../schemas/loan_schema.dart';
import '../../services/loan_service.dart' as loan_service;
import '../../services/reminder_scheduler.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/error_reporter.dart';
import '../../utilities/is_premium_user_utilities.dart';
import '../../utilities/jalaali_calculations.dart';
import '../../utilities/js_values.dart';
import '../../utilities/loan_installments_utilities.dart';
import '../../utilities/loan_schedule_utilities.dart';
import '../../utilities/user_facing_error.dart';
import '../reminder/reminder_notifier.dart';
import '../transaction/transaction_notifier.dart';
import '../user/user_notifier.dart';

export '../../index_db/simple_stores.dart' show Rec;

const String _duplicateLoanMessage = 'تسهیلات فعالی با همین عنوان و بانک وجود دارد.';

/// The duplicate-loan refusal (already toasted).
class DuplicateLoanError implements Exception, UserFacingError {
  const DuplicateLoanError();
  @override
  String toString() => _duplicateLoanMessage;
}

String readStoredLoanSortMode() {
  try {
    final stored = localStorage.getItem(LOAN_SORT_MODE_KEY);
    if (LOAN_SORT_MODES.values.contains(stored)) return stored!;
  } catch (_) {
    // Storage unavailable: the default order
  }
  return LOAN_SORT_MODES['NEAREST_DUE']!;
}

int _count(Object? v) {
  final n = jsNumber(v);
  return n.isNaN ? 0 : n.toInt();
}

int _paidCount(Rec loan) => (loan['paidPayments'] as List?)?.length ?? 0;

/// A month's installments (loanPaymentsByMonth): { key: 'jy/jm', payments }.
typedef LoanMonth = ({String key, List<Rec> payments});

class LoanState {
  const LoanState({this.loans = const [], this.sortMode = 'nearest-due'});

  final List<Rec> loans;

  /// LOAN_SORT_MODES value; a per-device preference, not synced.
  final String sortMode;

  LoanState copyWith({List<Rec>? loans, String? sortMode}) =>
      LoanState(loans: loans ?? this.loans, sortMode: sortMode ?? this.sortMode);

  /// Every installment of every loan, grouped by its month ('jy/jm', the
  /// month and year as getInstallmentDate writes them), each month sorted by
  /// day and the months in order.
  List<LoanMonth> get loanPaymentsByMonth {
    final paymentsByMonthYear = <String, List<Rec>>{};

    for (final loan in loans) {
      final totalPaymentsCount = int.tryParse('${loan['totalPaymentsCount']}'.split('.').first) ?? 0;
      final installments = [for (final d in (loan['installments'] as List? ?? const [])) if (d is Map) d];

      for (var i = 0; i < totalPaymentsCount; i++) {
        // every N days, weeks, months or years, as the loan says
        final paymentDate = getInstallmentDate(loan, i + 1);
        final parts = paymentDate.split('/');
        final monthYearKey = '${parts[0]}/${parts[1]}';
        final paymentsArray = paymentsByMonthYear.putIfAbsent(monthYearKey, () => []);

        Map details = const {};
        for (final d in installments) {
          if (d['number'] == i + 1) {
            details = d;
            break;
          }
        }
        final installment = <String, dynamic>{
          'loanId': loan['id'],
          'title': loan['title'],
          // its own amount when it was changed, else the loan's
          'amount': jsTruthy(details['amount']) ? details['amount'] : loan['amount'],
          'loanAmount': loan['amount'],
          'paidAt': details['paidAt'],
          'transactionId': details['transactionId'],
          'paidPayments': loan['paidPayments'],
          'date': paymentDate,
          'currentPayment': i + 1,
          'totalPaymentsCount': totalPaymentsCount,
          'currency': loan['currency'],
          'icon': loan['icon'],
          'color': loan['color'],
          'counterparty': loan['counterparty'],
        };

        // Insert the installment in the correct position to keep the array sorted
        final next = parts.map((p) => int.tryParse(p) ?? 0).toList();
        var insertIndex = 0;
        while (insertIndex < paymentsArray.length) {
          final existing = '${paymentsArray[insertIndex]['date']}'.split('/').map((p) => int.tryParse(p) ?? 0).toList();
          // Compare year -> month -> day
          if (next[0] < existing[0] ||
              (next[0] == existing[0] && next[1] < existing[1]) ||
              (next[0] == existing[0] && next[1] == existing[1] && next[2] < existing[2])) {
            break;
          }
          insertIndex++;
        }
        paymentsArray.insert(insertIndex, installment);
      }
    }

    final months = [for (final e in paymentsByMonthYear.entries) (key: e.key, payments: e.value)];
    months.sort((a, b) {
      final pa = a.key.split('/').map(int.parse).toList();
      final pb = b.key.split('/').map(int.parse).toList();
      return pa[0] != pb[0] ? pa[0] - pb[0] : pa[1] - pb[1];
    });
    return months;
  }

  bool _isPast(String key, {DateTime? now}) {
    final today = getCurrentJalaaliDateTime(now: now).split('/').map(int.parse).toList();
    final p = key.split('/').map(int.parse).toList();
    return p[0] < today[0] || (p[0] == today[0] && p[1] < today[1]);
  }

  List<LoanMonth> get pastLoans => [for (final m in loanPaymentsByMonth) if (_isPast(m.key)) m];

  List<LoanMonth> get remainingLoans => [for (final m in loanPaymentsByMonth) if (!_isPast(m.key)) m];

  List<Rec> get onGoingLoans => [for (final loan in loans) if (_paidCount(loan) < _count(loan['totalPaymentsCount'])) loan];

  List<Rec> get finishedLoans =>
      [for (final loan in loans) if (_paidCount(loan) >= _count(loan['totalPaymentsCount'])) loan];

  Rec? loanById(Object? id) {
    for (final loan in loans) {
      if (loan['id'] == id) return loan;
    }
    return null;
  }
}

final loanProvider = NotifierProvider<LoanNotifier, LoanState>(LoanNotifier.new);

Object? _loanBankKey(Rec loan) {
  final counterparty = loan['counterparty'];
  return counterparty is Map && counterparty['type'] == 'bank' && jsTruthy(counterparty['key'])
      ? counterparty['key']
      : null;
}

bool _isLoanActive(Rec loan) => _paidCount(loan) < jsNumber(loan['totalPaymentsCount']);

// Same title is fine unless the other loan still has unpaid installments
// and has the same bank (no bank on both counts as the same)
Rec? _findDuplicateLoan(List<Rec> loans, Rec loan) {
  for (final other in loans) {
    if (other['id'] != loan['id'] &&
        '${other['title']}'.trim() == '${loan['title']}'.trim() &&
        _isLoanActive(other) &&
        _loanBankKey(other) == _loanBankKey(loan)) {
      return other;
    }
  }
  return null;
}

// The loan as it's saved: a deep plain copy; installments is kept in step
// with paidPayments.
Rec _toStoredLoan(Rec loan) {
  final plain = Map<String, dynamic>.from(jsonDecode(jsonEncode(loan)) as Map);
  return {...plain, 'installments': normalizeInstallments(plain)};
}

Never _premiumPurchase() {
  eventBus.publish(AppEvents.premiumPurchase, 'loan');
  throw const PremiumPurchaseError();
}

class LoanNotifier extends Notifier<LoanState> {
  @override
  LoanState build() => LoanState(sortMode: readStoredLoanSortMode());

  void setSortMode(String mode) {
    state = state.copyWith(sortMode: mode);
    try {
      localStorage.setItem(LOAN_SORT_MODE_KEY, mode);
    } catch (_) {
      // Storage unavailable: the choice lasts until the app restarts
    }
  }

  // After every loan's index, so a new loan goes at the end of the manual order
  int nextLoanIndex() {
    num max = -1;
    for (final loan in state.loans) {
      final index = jsNumber(loan['index'] ?? 0);
      if (index > max) max = index;
    }
    return max.toInt() + 1;
  }

  /// Saves a dragged order: each loan's index is its place in the list. Only
  /// the ones that moved are saved, with a new lastModified to sync.
  Future<void> reorderLoans(List<Rec> orderedLoans) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final moved = [
      for (var index = 0; index < orderedLoans.length; index++)
        if (orderedLoans[index]['index'] != index)
          _toStoredLoan({...orderedLoans[index], 'index': index, 'lastModified': now}),
    ];
    if (moved.isEmpty) return;

    await Future.wait(moved.map(idbUpdateLoan));

    final byId = {for (final loan in moved) loan['id']: loan};
    state = state.copyWith(loans: [for (final loan in state.loans) byId[loan['id']] ?? loan]);
  }

  /// Saves the loan with these changes, then shows them: the store changes
  /// only once IndexedDB has the loan, so a failed save never looks paid.
  Future<Rec> saveLoanChanges(Rec loan, Map<String, dynamic> changes) async {
    final updatedLoan = _toStoredLoan({...loan, ...changes, 'lastModified': DateTime.now().millisecondsSinceEpoch});

    try {
      await idbUpdateLoan(updatedLoan);
    } catch (error, stack) {
      toast.error('ذخیره تغییرات قسط انجام نشد. دوباره تلاش کنید.');
      reportError(error, stackTrace: stack, context: {'where': '[LoanStore] saving a loan failed', 'loanId': loan['id']});
      rethrow;
    }

    state = state.copyWith(loans: [for (final l in state.loans) l['id'] == updatedLoan['id'] ? updatedLoan : l]);
    // a paid installment's reminders stop, an unpaid one's come back
    unawaited(rescheduleReminders());
    return updatedLoan;
  }

  Future<void> getLoans() async {
    try {
      final loanList = await idbGetLoans();
      // loans saved before installments existed get theirs here; it's saved
      // with the loan's next change
      state = state.copyWith(loans: [
        for (final l in loanList)
          if (l['isDeleted'] != true) {...l, 'installments': normalizeInstallments(l)},
      ]);
    } catch (error) {
      toast.error('برای ادامه نیازمند اتصال به اینترنت هستید.');
      rethrow;
    }
  }

  Future<Rec> addLoan(Rec loan) async {
    final loans = await idbGetLoans();
    final onGoingLoans = [
      for (final l in loans)
        if (l['isDeleted'] != true && _paidCount(l) < jsNumber(l['totalPaymentsCount'])) l,
    ];

    final isPremium = await isPremiumUser();
    if (!isPremium && onGoingLoans.length >= 2) _premiumPurchase();

    final loanId = ObjectId();
    if (_findDuplicateLoan(state.loans, loan) != null) {
      toast.error(_duplicateLoanMessage);
      throw const DuplicateLoanError();
    }

    final newLoan = _toStoredLoan({
      'id': loanId.toHexString(),
      'user': ref.read(userProvider).get<String>('id'),
      ...loan,
      'lastModified': DateTime.now().millisecondsSinceEpoch,
    });

    try {
      validateLoan(newLoan);
    } on SchemaValidationError catch (error) {
      toast.error(error.message);
      rethrow;
    }

    // at the end of the manual order
    newLoan['index'] = nextLoanIndex();
    await idbStoreLoan(newLoan);
    state = state.copyWith(loans: [...state.loans, newLoan]);
    unawaited(rescheduleReminders());
    return newLoan;
  }

  Future<void> editLoan(Rec loan) async {
    final isPremium = await isPremiumUser();
    if (!isPremium) _premiumPurchase();

    final newLoan = _toStoredLoan({...loan, 'lastModified': DateTime.now().millisecondsSinceEpoch});
    final duplicatedLoan = _findDuplicateLoan(state.loans, newLoan);

    try {
      validateLoan(newLoan);
    } on SchemaValidationError catch (error) {
      toast.error(error.message);
      rethrow;
    }

    if (duplicatedLoan != null) {
      toast.error(_duplicateLoanMessage);
      throw const DuplicateLoanError();
    }

    await idbUpdateLoan(newLoan);
    state = state.copyWith(loans: [for (final l in state.loans) newLoan['id'] != l['id'] ? l : newLoan]);
    unawaited(rescheduleReminders());
  }

  /// Links a recorded transaction to a paid installment.
  Future<void> linkInstallmentTransaction(Object? loanId, int number, String transactionId) async {
    final loan = state.loanById(loanId);
    if (loan == null) throw StateError('Loan not found');
    await saveLoanChanges(loan, {
      'installments': setInstallmentDetails(loan, number, {'transactionId': transactionId}),
    });
  }

  /// Sets one installment's own amount; the loan's amount clears it.
  Future<void> setInstallmentAmount(Object? loanId, int number, String amount) async {
    final loan = state.loanById(loanId);
    if (loan == null) throw StateError('Loan not found');

    final details = {...getInstallmentDetails(loan, number)}..remove('amount');
    final others = [
      for (final d in (loan['installments'] as List? ?? const []))
        if (d is Map && d['number'] != number) Map<String, dynamic>.from(d),
    ];
    final isLoanAmount = removeCommas(amount) == removeCommas(loan['amount']);

    await saveLoanChanges(loan, {
      'installments': normalizeInstallments({
        ...loan,
        'installments': [...others, isLoanAmount ? details : {...details, 'amount': amount}],
      }),
    });
  }

  /// Back to unpaid. With [deleteTransaction] its recorded transaction is
  /// deleted too (the wallet gets the amount back). Returns false when the
  /// free plan doesn't allow it.
  Future<bool> markInstallmentUnpaid(Object? loanId, int number, {bool deleteTransaction = false}) async {
    final loan = state.loanById(loanId);
    if (loan == null) return false;

    final transactionId = getInstallmentDetails(loan, number)['transactionId'];
    final isAllowed = await togglePayment(loanId, number, false);
    if (!isAllowed) return false;

    if (deleteTransaction && jsTruthy(transactionId)) {
      final transaction = await idbGetTransactionById('$transactionId');
      if (transaction != null && transaction['isDeleted'] != true) {
        // the store deletes it in the shape it lists: wallet and category as maps
        final populated = await idbGetPopulatedTransaction(transaction);
        if (populated != null) await ref.read(transactionProvider.notifier).deleteTransaction(populated);
      }
    }
    return true;
  }

  // server actions //
  Future<List<Rec>> getServerLoans() async {
    try {
      final res = await loan_service.getLoans();
      return [for (final r in res as List) Map<String, dynamic>.from(r as Map)];
    } catch (error) {
      debugPrint('Server sync failed: $error');
      rethrow;
    }
  }

  Future<dynamic> insertManyLoansIntoServer(List<Rec> loans) async {
    try {
      return await loan_service.insertManyLoansIntoServer(loans);
    } catch (error) {
      debugPrint('Server sync failed: $error');
      rethrow;
    }
  }

  Future<void> deleteLoan(Rec loan) async {
    final loanId = loan['id'];
    final loanToDelete =
        _toStoredLoan({...loan, 'lastModified': DateTime.now().millisecondsSinceEpoch, 'isDeleted': true});

    await idbUpdateLoan(loanToDelete);
    state = state.copyWith(loans: [for (final l in state.loans) if (l['id'] != loanId) l]);

    // its reminders go with it; that reschedules too
    await ref.read(reminderProvider.notifier).deleteTargetReminders({'type': 'loan', 'id': loanId});
  }

  Future<bool> togglePayment(Object? loanId, int installmentNumber, bool isChecked) async {
    final loan = state.loanById(loanId);
    if (loan == null) return false;

    final currentPaid = [for (final n in (loan['paidPayments'] as List? ?? const [])) n];
    final isCurrentlyPaid = currentPaid.contains(installmentNumber);

    // Allow marking as paid always
    if (isChecked && !isCurrentlyPaid) {
      final paidPayments = [...currentPaid, installmentNumber];
      await saveLoanChanges(loan, {
        'paidPayments': paidPayments,
        'installments': markInstallmentPaid(
          {...loan, 'paidPayments': paidPayments},
          installmentNumber,
          getCurrentJalaaliDateTime(),
        ),
      });
      return true;
    }

    // Unmarking (marking as unpaid) - validate
    if (!isChecked && isCurrentlyPaid) {
      final isPremium = await isPremiumUser();
      if (!isPremium) {
        final isLoanCurrentlyFullyPaid = currentPaid.length == jsNumber(loan['totalPaymentsCount']);
        if (isLoanCurrentlyFullyPaid && state.onGoingLoans.length >= 2) return false;
      }

      // installments loses this number's paid date when it's saved
      await saveLoanChanges(loan, {
        'paidPayments': [for (final n in currentPaid) if (n != installmentNumber) n],
      });
      return true;
    }

    return true;
  }
}
