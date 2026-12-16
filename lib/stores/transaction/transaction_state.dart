// Port of stores/transaction/state.js. The getters that don't depend on the
// filter store are derived providers in transaction_notifier.dart; the
// filter-based ones (filteredTransactions, groupedTransactionsByDate,
// visibleGroups, transactionTotalReport, lastSalaryTransaction,
// hasMoreGroups) come with the filter store in Phase 7.
import '../../index_db/simple_stores.dart' show Rec;
import '../../modules/balance_ledger/balance_ledger.dart' show NewerEffect, roundBalance;

export '../../index_db/simple_stores.dart' show Rec;

class TransactionState {
  const TransactionState({
    this.transactionList = const [],
    this.currentBatchSize = 5,
    this.currentIndex = 0,
    this.isLoading = false,
    this.isFetchingTransaction = false,
  });

  /// Populated, non-deleted transactions.
  final List<Rec> transactionList;
  final int currentBatchSize;
  final int currentIndex;
  final bool isLoading;
  final bool isFetchingTransaction;

  TransactionState copyWith({
    List<Rec>? transactionList,
    int? currentBatchSize,
    int? currentIndex,
    bool? isLoading,
    bool? isFetchingTransaction,
  }) =>
      TransactionState(
        transactionList: transactionList ?? this.transactionList,
        currentBatchSize: currentBatchSize ?? this.currentBatchSize,
        currentIndex: currentIndex ?? this.currentIndex,
        isLoading: isLoading ?? this.isLoading,
        isFetchingTransaction: isFetchingTransaction ?? this.isFetchingTransaction,
      );
}

/// The remainingBalanceById getter: the source wallet's balance right after
/// each transaction, derived from the wallets' current balances.
class RemainingBalances {
  const RemainingBalances(this._currentBalances, this._newerEffects);

  final Map<Object?, num> _currentBalances;
  final Map<Object?, NewerEffect> _newerEffects;

  bool has(Object? transactionId) => _currentBalances.containsKey(_newerEffects[transactionId]?.walletId);

  num? get(Object? transactionId) {
    if (!has(transactionId)) return null;
    final effect = _newerEffects[transactionId]!;
    return roundBalance(_currentBalances[effect.walletId]! - (effect.newerSum ?? 0));
  }

  /// A transfer's destination wallet balance, the same way.
  num? getDestination(Object? transactionId) {
    final destination = _newerEffects[transactionId]?.destination;
    if (destination == null || !_currentBalances.containsKey(destination.walletId)) return null;
    return roundBalance(_currentBalances[destination.walletId]! - destination.newerSum);
  }
}
