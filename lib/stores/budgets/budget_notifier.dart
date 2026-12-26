// Port of stores/budgets/{state,getters,actions}.js (Pinia store `budgets`,
// client 1.25.2). Budgets are kept populated (their category record); the
// store saves them with the category id. Same actions, toasts and errors.
//
// The getters that read other stores are providers here:
// [currentMonthBudgetsProvider] (getCurrentMonthBudgets) and
// [populatedBudgetsProvider] (populatedBudgets).
// Hook for a later phase: [BudgetNotifier.createNotification] =
// notificationsStore.createNotification (Phase 9).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../composables/use_main_currency.dart';
import '../../constants/budget_sort.dart';
import '../../index_db/budgets.dart';
import '../../index_db/simple_stores.dart' show Rec;
import '../../libs/object_id.dart';
import '../../modules/event_bus/event_bus.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../plugins/toast/toast.dart';
import '../../schemas/budget_schema.dart';
import '../../services/budget_service.dart' as budget_service;
import '../../utilities/compare_jalaali_date_utilities.dart';
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/is_premium_user_utilities.dart';
import '../../utilities/jalaali_calculations.dart';
import '../../utilities/js_array.dart';
import '../../utilities/js_values.dart';
import '../../utilities/transaction_currency_utilities.dart' show isRialOrToman;
import '../../utilities/user_facing_error.dart';
import '../budget_filter/budget_filter_notifier.dart';
import '../category/category_notifier.dart';
import '../transaction/transaction_notifier.dart';
import '../user/user_notifier.dart';

export '../../index_db/simple_stores.dart' show Rec;

String readStoredBudgetSortMode() {
  final stored = localStorage.getItem(BUDGET_SORT_MODE_KEY);
  return BUDGET_SORT_MODES.values.contains(stored) ? stored! : BUDGET_SORT_MODES['CUSTOM']!;
}

class BudgetState {
  const BudgetState({this.budgets = const [], this.sortMode = 'custom'});

  final List<Rec> budgets;

  /// BUDGET_SORT_MODES value; a per-device preference, not synced.
  final String sortMode;

  BudgetState copyWith({List<Rec>? budgets, String? sortMode}) =>
      BudgetState(budgets: budgets ?? this.budgets, sortMode: sortMode ?? this.sortMode);

  /// sortedBudgets: by index.
  List<Rec> get sortedBudgets => jsSorted(
        budgets.where((b) => b['isDeleted'] != true),
        (a, b) => (jsNumber(a['index']) - jsNumber(b['index'])).sign.toInt(),
      );
}

bool _dateGte(Object? a, Object? b) {
  try {
    return compareJalaaliDates('$a', '$b') >= 0;
  } catch (_) {
    return false;
  }
}

/// getBudgetsInRange: the budgets lying inside [from]..[to].
List<Rec> budgetsInRange(List<Rec> sortedBudgets, Object? from, Object? to) => [
      for (final budget in sortedBudgets)
        if (() {
          final date = budget['date'] as Map?;
          final budgetFrom = date?['from'];
          final budgetTo = date?['to'];
          if (!jsTruthy(budgetFrom) || !jsTruthy(from) || !jsTruthy(budgetTo) || !jsTruthy(to)) return false;
          return _dateGte(budgetFrom, from) && _dateGte(to, budgetTo);
        }())
          budget,
    ];

/// getBudgetTransactions: the transactions a budget counts as spent: in its
/// period and currency, in its category (a head category with its subs), or
/// every expense for a budget of all categories. Toman and rial are one
/// money: a toman budget counts rial wallets too (in its unit, see
/// [budgetTransactionAmount]).
List<Rec> budgetTransactions(Rec budget, List<Rec> transactionsInRange) {
  final category = budget['category'] as Map? ?? const {};
  final isHead = !jsTruthy(category['parentId']);
  return [
    for (final t in transactionsInRange)
      if (() {
        final walletCurrency = (t['resource'] as Map?)?['currency'];
        final sameCurrency = walletCurrency == budget['currency'] ||
            (isRialOrToman(walletCurrency) && isRialOrToman(budget['currency']));
        if (!sameCurrency) return false;
        final txCategory = t['category'] as Map? ?? const {};
        if (category['id'] == 'all') return t['type'] == 'expense';
        if (isHead) return txCategory['id'] == category['id'] || txCategory['parentId'] == category['id'];
        return txCategory['id'] == category['id'];
      }())
        t,
  ];
}

List<Rec> _transactionsInRange(List<Rec> transactionList, Map? date) => [
      for (final t in transactionList)
        if (_dateGte(t['date'], date?['from']) && _dateGte(date?['to'], t['date'])) t,
    ];

/// getBudgetTransactionAmount: a transaction's amount in its budget's unit:
/// a rial wallet's 100,000 is 10,000 in a toman budget.
num budgetTransactionAmount(Rec transaction, Rec budget, [MainCurrency? main]) {
  final n = jsNumber(transaction['amount']);
  final amount = n.isNaN ? 0 : n;
  final currency = (transaction['resource'] as Map?)?['currency'];
  if (currency == budget['currency']) return amount;
  return (main ?? const MainCurrency(mainCurrency: null)).convertToCurrency(amount, currency, budget['currency']);
}

/// The transactions [budget] counts, in its dates (getBudgetTransactions).
List<Rec> budgetTransactionsOf(Rec budget, List<Rec> transactionList) =>
    budgetTransactions(budget, _transactionsInRange(transactionList, budget['date'] as Map?));

/// getPopulatedBudget: the budget with what it spent (formatted with commas).
Rec populateBudget(Rec budget, List<Rec> transactionList, [MainCurrency? main]) {
  final spent = budgetTransactionsOf(budget, transactionList)
      .fold<num>(0, (acc, t) => budgetTransactionAmount(t, budget, main) + acc);
  return {...budget, 'spent': formatNumberWithCommas(jsNum(spent))};
}

num _spentShare(Rec budget) {
  final share = jsNumber(removeCommas(budget['spent'])) / jsNumber(removeCommas(budget['amount']));
  return share.isNaN || share.isInfinite ? 0 : share;
}

/// getCurrentMonthBudgets: the budget filter's period, populated, in the
/// chosen order (the most spent share first when sorted by spent).
List<Rec> currentMonthBudgetsOf(BudgetState state, Map<String, dynamic> filterDate, List<Rec> transactionList,
    [MainCurrency? main]) {
  final populated = [
    for (final budget in budgetsInRange(state.sortedBudgets, filterDate['from'], filterDate['to']))
      populateBudget(budget, transactionList, main),
  ];
  if (state.sortMode != BUDGET_SORT_MODES['SPENT']) return populated;
  // the sort is stable, so ties keep the index
  return jsSorted(populated, (a, b) => (_spentShare(b) - _spentShare(a)).sign.toInt());
}

final budgetProvider = NotifierProvider<BudgetNotifier, BudgetState>(BudgetNotifier.new);

final currentMonthBudgetsProvider = Provider<List<Rec>>((ref) => currentMonthBudgetsOf(
      ref.watch(budgetProvider),
      ref.watch(budgetFilterProvider.select((s) => s.date)),
      ref.watch(transactionProvider.select((s) => s.transactionList)),
      ref.watch(mainCurrencyProvider),
    ));

final populatedBudgetsProvider = Provider<List<Rec>>((ref) {
  final transactions = ref.watch(transactionProvider.select((s) => s.transactionList));
  final main = ref.watch(mainCurrencyProvider);
  return [for (final budget in ref.watch(budgetProvider).sortedBudgets) populateBudget(budget, transactions, main)];
});

Never _premiumPurchase() {
  eventBus.publish(AppEvents.premiumPurchase, 'budget');
  throw const PremiumPurchaseError();
}

class BudgetNotifier extends Notifier<BudgetState> {
  /// notificationsStore.createNotification({title, body}) (Phase 9).
  static void Function(Ref ref, {required String title, required String body})? createNotification;

  @override
  BudgetState build() => BudgetState(sortMode: readStoredBudgetSortMode());

  List<Rec> get _currentMonthBudgets => currentMonthBudgetsOf(
        state,
        ref.read(budgetFilterProvider).date,
        ref.read(transactionProvider).transactionList,
      );

  Future<List<Rec>> getServerBudgets() async {
    try {
      final res = await budget_service.getBudgets();
      return [for (final b in res as List? ?? const []) Map<String, dynamic>.from(b as Map)];
    } catch (error) {
      debugPrint('Server sync failed: $error');
      rethrow;
    }
  }

  Future<dynamic> insertManyBudgetsIntoServer(List<Rec> budgets) async {
    try {
      return await budget_service.insertManyBudgetsIntoServer(budgets);
    } catch (error) {
      debugPrint('Server sync failed: $error');
      rethrow;
    }
  }

  Future<void> getBudgets() async {
    try {
      final budgets = await idbGetBudgets();
      state = state.copyWith(budgets: [for (final b in budgets) if (b['isDeleted'] != true) b]);
    } catch (error) {
      toast.error('برای ادامه نیازمند اتصال به اینترنت هستید.');
      rethrow;
    }
  }

  void _checkDuplicate(Rec budget, {Object? exceptId}) {
    final categoryId = (budget['category'] as Map?)?['id'];
    final duplicated = _currentMonthBudgets.any((b) =>
        b['id'] != exceptId && (b['category'] as Map?)?['id'] == categoryId && b['currency'] == budget['currency']);
    if (duplicated) {
      toast.error('قبلا یه بودجه برای این دسته‌بندی ثبت کردی.');
      throw const UserFacingException('قبلا یه بودجه برای این دسته‌بندی ثبت کردی');
    }
  }

  void _validate(Rec budget) {
    try {
      validateBudget(budget);
    } on SchemaValidationError catch (error) {
      toast.error(error.message);
      rethrow;
    }
  }

  Future<void> addBudget(Rec budget) async {
    final current = _currentMonthBudgets;
    if (!await isPremiumUser() && current.length >= 2) _premiumPurchase();

    final category = budget['category'] as Map?;
    final newBudget = <String, dynamic>{
      ...budget,
      'user': ref.read(userProvider).get<String>('id'),
      'id': ObjectId().toHexString(),
      'date': {...?(budget['date'] as Map?)},
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'category': category?['id'],
      'index': current.length,
      'isAllCategories': category?['id'] == 'all',
    };
    _validate(newBudget);
    _checkDuplicate(budget);

    final populated = await idbStoreBudget(newBudget);
    state = state.copyWith(budgets: [...state.budgets, populated]);
  }

  void setSortMode(String mode) {
    state = state.copyWith(sortMode: mode);
    try {
      localStorage.setItem(BUDGET_SORT_MODE_KEY, mode);
    } catch (_) {
      // Storage unavailable: the choice lasts until the app restarts
    }
  }

  /// Saves the budgets' order as their indexes. The store is updated once,
  /// after every moved budget is saved, so the list never shows a half-saved
  /// order.
  Future<void> reorderBudgets(List<Rec> budgets) async {
    if (!await isPremiumUser()) _premiumPurchase();
    final indexById = {for (var i = 0; i < budgets.length; i++) budgets[i]['id']: i};
    final moved = [
      for (final b in state.budgets)
        if (indexById.containsKey(b['id']) && b['index'] != indexById[b['id']]) b,
    ];
    if (moved.isEmpty) return;
    final saved = await Future.wait([
      for (final b in moved)
        idbUpdateBudget({
          ...b,
          'date': {...?(b['date'] as Map?)},
          'category': (b['category'] as Map?)?['id'],
          'index': indexById[b['id']],
          'lastModified': DateTime.now().millisecondsSinceEpoch,
        }),
    ]);
    final savedById = {for (final b in saved) b['id']: b};
    state = state.copyWith(budgets: [for (final b in state.budgets) savedById[b['id']] ?? b]);
  }

  Future<void> updateBudget(Rec budget, {bool updateStore = true}) async {
    if (!await isPremiumUser()) _premiumPurchase();
    // stored with its spent too, like the JS spread of the populated budget
    final newBudget = <String, dynamic>{
      ...budget,
      'date': {...?(budget['date'] as Map?)},
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'category': (budget['category'] as Map?)?['id'],
    };
    _validate(newBudget);
    _checkDuplicate(budget, exceptId: budget['id']);

    final updated = await idbUpdateBudget(newBudget);
    if (updateStore) {
      state = state.copyWith(budgets: [for (final b in state.budgets) b['id'] != updated['id'] ? b : updated]);
    }
  }

  Future<void> deleteBudget(Rec budget) async {
    await idbUpdateBudget({
      ...budget,
      'date': {...?(budget['date'] as Map?)},
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'category': (budget['category'] as Map?)?['id'],
      'isDeleted': true,
    });
    await getBudgets();
  }

  /// The previous month's budgets, copied into the budget filter's period.
  /// Like the JS forEach, each copy runs without waiting for the others.
  Future<void> copyPreviousMonthBudgets() async {
    final filterDate = ref.read(budgetFilterProvider).date;
    final previous = budgetsInRange(
      state.sortedBudgets,
      getPreviousMonthJalaali(filterDate['from'] as String?),
      getPreviousMonthJalaali(filterDate['to'] as String?),
    );
    if (!await isPremiumUser() && previous.length > 2) _premiumPurchase();
    if (previous.isEmpty) return;
    for (final budget in previous) {
      unawaited(addBudget({
        ...budget,
        'date': {'from': filterDate['from'], 'to': filterDate['to']},
        'id': '',
      }).then((_) {}, onError: (Object error) => debugPrint('$error')));
    }
  }

  /// After a transaction is added: warn at 70% and 90% of its budget.
  void checkForBudgetLimit(Rec transaction) {
    final transactionCategoryId = transaction['category'] is Map
        ? (transaction['category'] as Map)['id']
        : transaction['category'];
    final transactionDate = transaction['date'];
    final categoryMap = ref.read(categoryProvider).categoryMap;

    Rec? budget;
    for (final b in state.sortedBudgets) {
      final date = b['date'] as Map?;
      final inRange = _dateGte(transactionDate, date?['from']) && _dateGte(date?['to'], transactionDate);
      final category = b['category'] as Map? ?? const {};
      var sameCategory = category['id'] == transactionCategoryId;
      if (!sameCategory && !jsTruthy(category['parentId'])) {
        sameCategory = categoryMap['$transactionCategoryId']?['parentId'] == category['id'];
      }
      if (sameCategory && inRange) {
        budget = b;
        break;
      }
    }
    if (budget == null) return;

    final populated = populateBudget(budget, ref.read(transactionProvider).transactionList, ref.read(mainCurrencyProvider));
    final percent = jsNumber(removeCommas(populated['spent'])) / jsNumber(removeCommas(populated['amount'])) * 100;
    if (!(percent >= 70)) return;

    final title = 'حواست به بودجه‌ ${(populated['category'] as Map?)?['name']} هست؟';
    final body = percent >= 90 ? '🔴بیشتر از 90 درصد از بودجه‌ت رو خرج کردی!' : '🟠بیشتر از 70 درصد از بودجه‌ت رو خرج کردی!';
    createNotification?.call(ref, title: title, body: body);
  }
}
