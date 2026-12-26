// Port of stores/debt/{state,getter,actions}.js (Pinia store `debt`, client
// 2.0): the debts and claims of the old debt records (a contact owes or is
// owed an amount). Kept when deleted (isDeleted) so the deletion syncs.
// The debts page's custom order is the contacts' debtIndex.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/debt_sort.dart';
import '../../index_db/simple_stores.dart' show Rec, idbGetDebts, idbStoreDebt, idbUpdateDebt;
import '../../libs/object_id.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../plugins/toast/toast.dart';
import '../../schemas/debt_schema.dart';
import '../../services/debt_service.dart' as debt_service;
import '../../utilities/data_convertor_utilities.dart';
import '../../utilities/get_formatted_date.dart';
import '../../utilities/jalaali_calculations.dart';
import '../../utilities/js_values.dart';
import '../category/category_notifier.dart';
import '../contacts/contacts_notifier.dart';
import '../transaction/transaction_notifier.dart';

export '../../index_db/simple_stores.dart' show Rec;

String readStoredDebtSortMode() {
  try {
    final stored = localStorage.getItem(DEBT_SORT_MODE_KEY);
    if (DEBT_SORT_MODES.values.contains(stored)) return stored!;
  } catch (_) {}
  return DEBT_SORT_MODES['CUSTOM']!;
}

/// A contact's debts (with their status) and balance per currency
/// (groupedDebts[contactId]).
typedef DebtGroup = ({List<Rec> debts, List<({String currency, int debtCount, num balance})> balances});

num _comparable(Object? date) {
  try {
    return jalaaliDateToComparable('$date');
  } catch (_) {
    return double.nan;
  }
}

/// groupedDebts: each living contact's debts (overdue or pending, unpaid
/// first by due date, then the paid ones newest first) and its balance per
/// currency (claims add, debts subtract; unpaid only), the currency with the
/// most debts first.
Map<Object?, DebtGroup> groupDebts(List<Rec> debts, List<Rec> contacts, {DateTime? now}) {
  final grouped = <Object?, ({List<Rec> debts, Map<String, ({int debtCount, num balance})> balances})>{};
  final currentDate = getCurrentJalaaliDateTime(now: now);

  for (final debt in debts) {
    final contactId = debt['contact'];
    final currency = jsTruthy(debt['currency']) ? '${debt['currency']}' : 'Unknown';
    final sign = debt['type'] == 'claim' ? 1 : -1;

    Rec? contact;
    for (final c in contacts) {
      if (c['id'] == contactId) contact = c;
    }
    if (contact == null || contact['isDeleted'] == true) continue;

    final group = grouped.putIfAbsent(contactId, () => (debts: <Rec>[], balances: {}));
    final status = _comparable(debt['due']) < _comparable(currentDate) ? 'overdue' : 'pending';
    group.debts.add({...debt, 'status': status});

    final balance = group.balances[currency] ?? (debtCount: 0, balance: 0);
    if (debt['isPaid'] != true) {
      final amount = jsNumber(debt['amount']);
      group.balances[currency] = (debtCount: balance.debtCount + 1, balance: balance.balance + sign * amount);
    } else {
      group.balances[currency] = balance;
    }
  }

  final result = <Object?, DebtGroup>{};
  for (final entry in grouped.entries) {
    int compare(Rec a, Rec b) {
      final aPaid = a['isPaid'] == true, bPaid = b['isPaid'] == true;
      if (aPaid && !bPaid) return 1;
      if (!aPaid && bPaid) return -1;
      final d = !aPaid ? _comparable(a['due']) - _comparable(b['due']) : _comparable(b['due']) - _comparable(a['due']);
      return d.isNaN ? 0 : d.sign.toInt();
    }

    final sortedDebts = [for (var i = 0; i < entry.value.debts.length; i++) (i, entry.value.debts[i])]
      ..sort((a, b) {
        final c = compare(a.$2, b.$2);
        return c != 0 ? c : a.$1 - b.$1;
      });
    final balances = [
      for (final b in entry.value.balances.entries) (currency: b.key, debtCount: b.value.debtCount, balance: jsNum(b.value.balance)),
    ];
    final sortedBalances = [for (var i = 0; i < balances.length; i++) (i, balances[i])]
      ..sort((a, b) {
        final c = b.$2.debtCount - a.$2.debtCount;
        return c != 0 ? c : a.$1 - b.$1;
      });
    result[entry.key] = (debts: [for (final e in sortedDebts) e.$2], balances: [for (final e in sortedBalances) e.$2]);
  }
  return result;
}

class DebtState {
  const DebtState({this.debts = const [], this.sortMode = 'custom'});

  final List<Rec> debts;

  /// How the debts page orders people. A per-device preference, not synced
  final String sortMode;

  DebtState copyWith({List<Rec>? debts, String? sortMode}) =>
      DebtState(debts: debts ?? this.debts, sortMode: sortMode ?? this.sortMode);

  /// sortedDebts: by index.
  List<Rec> get sortedDebts {
    final list = [for (final d in debts) if (d['isDeleted'] != true) d];
    final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])]
      ..sort((a, b) {
        final d = jsNumber(a.$2['index']) - jsNumber(b.$2['index']);
        return d.isNaN || d == 0 ? a.$1 - b.$1 : d.sign.toInt();
      });
    return [for (final e in indexed) e.$2];
  }
}

final debtProvider = NotifierProvider<DebtNotifier, DebtState>(DebtNotifier.new);

/// debtStore.groupedDebts
final groupedDebtsProvider = Provider<Map<Object?, DebtGroup>>(
    (ref) => groupDebts(ref.watch(debtProvider).debts, ref.watch(contactsProvider).contacts));

class DebtNotifier extends Notifier<DebtState> {
  @override
  DebtState build() => DebtState(sortMode: readStoredDebtSortMode());

  void setSortMode(String mode) {
    state = state.copyWith(sortMode: mode);
    try {
      localStorage.setItem(DEBT_SORT_MODE_KEY, mode);
    } catch (_) {
      // Storage unavailable: the choice lasts until the app restarts
    }
  }

  Future<List<Rec>> getServerDebts() async {
    try {
      final res = await debt_service.getDebts();
      return [for (final r in res as List) Map<String, dynamic>.from(r as Map)];
    } catch (error) {
      debugPrint('Server sync failed: $error');
      rethrow;
    }
  }

  Future<dynamic> insertManyDebtsIntoServer(List<Rec> debts) async {
    try {
      return await debt_service.insertManyDebtsIntoServer(debts);
    } catch (error) {
      debugPrint('Server sync failed: $error');
      rethrow;
    }
  }

  Future<void> getDebts() async {
    final debts = await idbGetDebts();
    state = state.copyWith(debts: [for (final d in debts) if (d['isDeleted'] != true) d]);
  }

  // +removeCommas(amount)
  num _amount(Object? amount) => jsNum(jsNumber(removeCommas(amount)));

  Future<void> addDebt(Rec debt) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final newDebt = <String, dynamic>{
      'id': ObjectId().toHexString(),
      'lastModified': now,
      'createdAt': now,
      'isDeleted': false,
      'isPaid': false,
      ...debt,
      'amount': _amount(debt['amount']),
    };

    try {
      validateDebt(newDebt);
    } on SchemaValidationError catch (error) {
      toast.error(error.message);
      rethrow;
    }

    await idbStoreDebt(newDebt);
    state = state.copyWith(debts: [...state.debts, newDebt]);
  }

  Future<void> editDebt(Rec debt) async {
    final updatedDebt = {...debt, 'amount': _amount(debt['amount']), 'lastModified': DateTime.now().millisecondsSinceEpoch};
    await idbUpdateDebt(updatedDebt);
    state = state.copyWith(debts: [for (final d in state.debts) updatedDebt['id'] != d['id'] ? d : updatedDebt]);
  }

  Future<void> deleteDebt(Rec debt) async {
    await idbUpdateDebt({...debt, 'lastModified': DateTime.now().millisecondsSinceEpoch, 'isDeleted': true});
    unawaited(getDebts());
  }

  Future<void> payDebt(Rec debt, bool hasTransaction, [Rec? selectedResource]) async {
    if (hasTransaction) {
      if (selectedResource == null) throw StateError('No resource is selected!');

      final date = getCurrentJalaaliDateTime();
      final categoryId = debt['type'] == 'debt' ? '680298af63628334c8873d56' : '680298af63628334c8873d44';
      Rec? category;
      for (final c in ref.read(categoryProvider).categories) {
        if (c['id'] == categoryId) category = c;
      }
      if (category == null) throw StateError('No category found!');

      final contact = ref.read(contactsProvider).contactById(debt['contact']);
      final description = '${debt['type'] == 'debt' ? 'پرداخت به' : 'دریافت از'} ${contact?['name']}';

      await ref.read(transactionProvider.notifier).addTransaction({
        'amount': debt['amount'],
        'category': category,
        'date': date,
        'description': description,
        'resource': selectedResource,
        'type': debt['type'] == 'debt' ? 'expense' : 'income',
      });
    }

    await idbUpdateDebt({...debt, 'isPaid': true, 'lastModified': DateTime.now().millisecondsSinceEpoch});
    unawaited(getDebts());
  }
}
