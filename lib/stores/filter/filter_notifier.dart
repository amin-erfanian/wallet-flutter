// Port of stores/filter/{state,getters,actions}.js (Pinia store `filter`,
// persisted to localStorage 'filter' like pinia-plugin-persistedstate).
// App.vue reset it when its version wasn't 3; [FilterNotifier.build] does the
// same. The state stays the JSON-like Map of the Pinia store.
//
// In Vue the transactions page edited `filter` in place (storeToRefs) and the
// filter-transactions sheet's immediate watcher filled in the dates when they
// were empty; here every change goes through [FilterNotifier.setFilter] and
// [FilterNotifier.ensureDates] does the filling in.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/transfer_categories.dart';
import '../../modules/storage_manager/local_storage.dart';
import '../../utilities/js_values.dart';
import '../../utilities/period_context_manager.dart';

const int filterStoreVersion = 3;
const String _storageKey = 'filter';

Map<String, dynamic> monthlyPeriodType() => {
      'key': 'monthly',
      'title': 'ماهانه',
      'startDay': {'label': '', 'value': 0},
      'canMoveSelection': true,
    };

/// state.js
Map<String, dynamic> initialFilterState({DateTime? now}) => {
      'version': filterStoreVersion,
      'filter': {
        'periodType': monthlyPeriodType(),
        'date': {'from': '', 'to': ''},
        'resourceIds': <Object?>[],
        'categoryIds': <Object?>[],
        'types': ['income', 'expense', 'transfer'],
        'showDeletedCategories': true,
        'showDeletedResources': true,
      },
      // Isolated period contexts
      'periodContexts': initializePeriodContexts(now: now),
      'knownResourceIds': <Object?>[],
      'knownCategoryIds': <Object?>[],
      'budgetFilter': {
        'periodType': monthlyPeriodType(),
        'date': {'from': '', 'to': ''},
      },
    };

Map<String, dynamic> _deepCopy(Map<String, dynamic> value) =>
    Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map);

int _int(Object? v) => jsNumber(v).isNaN ? 0 : jsNumber(v).toInt();

/// What the periodic filter (the period strip) needs from a filter store:
/// the filter store here, the budget-filter store in Phase 8.
abstract interface class PeriodStore {
  Map<String, dynamic> get periodFilter;
  void shiftMonthly(String direction);
  void shiftWeekly(String direction);
  void shiftYearly(String direction);
}

class FilterState {
  const FilterState(this.data);

  final Map<String, dynamic> data;

  Map<String, dynamic> get filter => Map<String, dynamic>.from(data['filter'] as Map);
  Map<String, dynamic> get periodContexts => Map<String, dynamic>.from(data['periodContexts'] as Map);
  Map<String, dynamic> get periodType => Map<String, dynamic>.from(filter['periodType'] as Map);
  Map<String, dynamic> get date => Map<String, dynamic>.from(filter['date'] as Map);
  List<Object?> get resourceIds => List<Object?>.from(filter['resourceIds'] as List? ?? const []);
  List<Object?> get categoryIds => List<Object?>.from(filter['categoryIds'] as List? ?? const []);
  List<Object?> get types => List<Object?>.from(filter['types'] as List? ?? const []);

  int get _startDay {
    final startDay = periodType['startDay'];
    return startDay is Map ? _int(startDay['value']) : 0;
  }

  /// getters.js currentDateRange: the range of the active period type.
  DateRangeMap currentDateRange({DateTime? now}) {
    final contexts = periodContexts;
    final contextYear = _int(contexts['contextYear']);
    switch (periodType['key']) {
      case 'yearly':
        return getYearlyDateRange(contextYear, _startDay);
      case 'monthly':
        return getMonthlyDateRange(contextYear, _int((contexts['monthlyContext'] as Map)['month']), _startDay);
      case 'weekly':
        return getWeeklyDateRange((contexts['weeklyContext'] as Map)['weekStartDate'] as String?, _startDay, now);
      case 'last7Days':
        return getLast7DaysRange(now: now);
      case 'last30Days':
        return getLast30DaysRange(now: now);
      case 'lastSalary':
        return getLastSalaryRange((contexts['lastSalary'] as Map?)?['date'] as String?, now: now);
      case 'fromStart':
        return getFromStartRange(null, now: now);
      case 'customPeriod':
        final custom = contexts['customPeriod'] as Map? ?? const {};
        // If no custom period dates are set, use default (Jan 1st to today)
        if (!jsTruthy(custom['from']) || !jsTruthy(custom['to'])) return getDefaultCustomPeriodRange(now: now);
        return {'from': custom['from'], 'to': custom['to']};
      default:
        return date;
    }
  }
}

final filterProvider = NotifierProvider<FilterNotifier, FilterState>(FilterNotifier.new);

class FilterNotifier extends Notifier<FilterState> implements PeriodStore {
  @override
  FilterState build() {
    Map<String, dynamic> data = initialFilterState();
    try {
      final raw = localStorage.getItem(_storageKey);
      if (raw != null) {
        final stored = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        // App.vue: a stored state of another version starts over
        if (stored['version'] == filterStoreVersion) data = {...data, ...stored};
      }
    } catch (_) {
      // a broken stored state starts over too
    }
    return FilterState(data);
  }

  void _commit(Map<String, dynamic> data) {
    state = FilterState(data);
    try {
      localStorage.setItem(_storageKey, jsonEncode(data));
    } catch (_) {
      // Storage unavailable: the filter lasts until the app restarts
    }
  }

  Map<String, dynamic> _copy() => _deepCopy(state.data);

  void _update(void Function(Map<String, dynamic> data) edit) {
    final data = _copy();
    edit(data);
    _commit(data);
  }

  Map<String, dynamic> _filterOf(Map<String, dynamic> data) => data['filter'] as Map<String, dynamic>;
  Map<String, dynamic> _contextsOf(Map<String, dynamic> data) => data['periodContexts'] as Map<String, dynamic>;
  int _startDayOf(Map<String, dynamic> data) {
    final startDay = (_filterOf(data)['periodType'] as Map)['startDay'];
    return startDay is Map ? _int(startDay['value']) : 0;
  }

  @override
  Map<String, dynamic> get periodFilter => state.filter;

  // ---------- actions.js ----------

  /// syncFilterList: new wallets / categories are checked; the ones the user
  /// unchecked stay unchecked (they are known).
  ({List<Object?> updated, List<Object?> knownIds}) _syncFilterList(
    List<Object?> filterItemIds,
    List<Map<String, dynamic>> realItems,
    List<Object?> knownIds, {
    required bool includeDeleted,
  }) {
    final known = knownIds.toSet();
    final validItemIds = [
      for (final item in realItems)
        if (includeDeleted || item['isDeleted'] != true) item['id'],
    ];
    final updated = [...filterItemIds];
    for (final id in validItemIds) {
      if (!updated.contains(id) && !known.contains(id)) updated.add(id);
    }
    return (updated: updated, knownIds: {...knownIds, ...validItemIds}.toList());
  }

  void syncWithResources(List<Map<String, dynamic>>? existingResources) {
    if (existingResources == null) return;
    final result = _syncFilterList(state.resourceIds, existingResources,
        List<Object?>.from(state.data['knownResourceIds'] as List? ?? const []),
        includeDeleted: true);
    _update((data) {
      _filterOf(data)['resourceIds'] = result.updated;
      data['knownResourceIds'] = result.knownIds;
    });
  }

  void syncWithCategories(List<Map<String, dynamic>>? existingCategories) {
    if (existingCategories == null) return;
    final result = _syncFilterList(
        state.categoryIds,
        // new here, so they start checked, also in a filter saved before them
        [...existingCategories, ...CONTACT_TRANSFER_CATEGORIES],
        List<Object?>.from(state.data['knownCategoryIds'] as List? ?? const []),
        includeDeleted: false);
    _update((data) {
      _filterOf(data)['categoryIds'] = result.updated;
      data['knownCategoryIds'] = result.knownIds;
    });
  }

  void setFilter(Map<String, dynamic> value) => _update((data) => data['filter'] = _deepCopy(value));

  /// Changes some fields of the filter (the v-model edits of the sheet).
  void patchFilter(Map<String, dynamic> patch) =>
      _update((data) => data['filter'] = _deepCopy({..._filterOf(data), ...patch}));

  void setBudgetFilter(Map<String, dynamic> value) => _update((data) => data['budgetFilter'] = _deepCopy(value));

  @override
  void shiftYearly(String direction) => _update((data) {
        final contexts = _contextsOf(data);
        final newYear = shiftYearlyContext(_int(contexts['contextYear']), direction);
        contexts['contextYear'] = newYear;
        (contexts['yearlyContext'] as Map)['year'] = newYear;
        _filterOf(data)['date'] = getYearlyDateRange(newYear, _startDayOf(data));
      });

  @override
  void shiftMonthly(String direction) => _update((data) {
        final contexts = _contextsOf(data);
        final next = shiftMonthlyContext(
            _int(contexts['contextYear']), _int((contexts['monthlyContext'] as Map)['month']), direction);
        contexts['contextYear'] = next.year;
        (contexts['monthlyContext'] as Map)['month'] = next.month;
        // Update weekly context to first week of new month
        (contexts['weeklyContext'] as Map)['weekStartDate'] = initializeWeeklyContextForMonth(next.year, next.month);
        _filterOf(data)['date'] = getMonthlyDateRange(next.year, next.month, _startDayOf(data));
      });

  @override
  void shiftWeekly(String direction) => _update((data) {
        final contexts = _contextsOf(data);
        final weekly = contexts['weeklyContext'] as Map;
        final newWeekStart = shiftWeeklyContext('${weekly['weekStartDate']}', direction);
        weekly['weekStartDate'] = newWeekStart;
        // contextYear and contextMonth follow the new week start date
        final weekDate = parseJalaaliDate(newWeekStart);
        if (weekDate != null) {
          contexts['contextYear'] = weekDate.jy;
          (contexts['monthlyContext'] as Map)['month'] = weekDate.jm;
        }
        _filterOf(data)['date'] = getWeeklyDateRange(newWeekStart, _startDayOf(data));
      });

  void updateContextYear(int year) => _update((data) {
        final contexts = _contextsOf(data);
        contexts['contextYear'] = year;
        (contexts['yearlyContext'] as Map)['year'] = year;
      });

  void updateMonthInContext(int month) => _update((data) {
        final contexts = _contextsOf(data);
        (contexts['monthlyContext'] as Map)['month'] = month;
        (contexts['weeklyContext'] as Map)['weekStartDate'] =
            initializeWeeklyContextForMonth(_int(contexts['contextYear']), month);
      });

  void updateWeekStartDate(String weekStartDate) => _update((data) {
        final contexts = _contextsOf(data);
        (contexts['weeklyContext'] as Map)['weekStartDate'] = weekStartDate;
        final weekDate = parseJalaaliDate(weekStartDate);
        if (weekDate != null) {
          contexts['contextYear'] = weekDate.jy;
          (contexts['monthlyContext'] as Map)['month'] = weekDate.jm;
        }
      });

  void updateCustomPeriod(Object? from, Object? to) => _update((data) {
        final custom = _contextsOf(data)['customPeriod'] as Map;
        custom['from'] = from;
        custom['to'] = to;
      });

  void updateLastSalaryDate(Object? date) =>
      _update((data) => (_contextsOf(data)['lastSalary'] as Map)['date'] = date);

  /// Switches the period type and restores its context; also sets the date
  /// to its range (what the callers did right after).
  void switchPeriodType(Map<String, dynamic> periodType) {
    _update((data) {
      _filterOf(data)['periodType'] = _deepCopy(periodType);
      final contexts = _contextsOf(data);
      final weekly = contexts['weeklyContext'] as Map;
      if (!jsTruthy(weekly['weekStartDate'])) {
        weekly['weekStartDate'] = initializeWeeklyContextForMonth(
            _int(contexts['contextYear']), _int((contexts['monthlyContext'] as Map)['month']));
      }
      final custom = contexts['customPeriod'] as Map;
      // If switching to custom period and no dates are set, initialize with default
      if (periodType['key'] == 'customPeriod' && (!jsTruthy(custom['from']) || !jsTruthy(custom['to']))) {
        final defaultRange = getDefaultCustomPeriodRange();
        custom['from'] = defaultRange['from'];
        custom['to'] = defaultRange['to'];
      }
    });
    patchFilter({'date': state.currentDateRange()});
  }

  /// Initialize period contexts if needed (called on app startup).
  void initializePeriodContextsIfNeeded() {
    final weekly = state.periodContexts['weeklyContext'] as Map? ?? const {};
    if (jsTruthy(weekly['weekStartDate'])) return;
    _update((data) {
      final contexts = _contextsOf(data);
      (contexts['weeklyContext'] as Map)['weekStartDate'] = initializeWeeklyContextForMonth(
          _int(contexts['contextYear']), _int((contexts['monthlyContext'] as Map)['month']));
    });
  }

  /// The filter-transactions sheet's immediate watcher: empty dates take the
  /// active period's range.
  void ensureDates() {
    final date = state.date;
    if (jsTruthy(date['from']) && jsTruthy(date['to'])) return;
    patchFilter({'date': state.currentDateRange()});
  }

  /// The lastSalaryTransaction watcher: the salary's date becomes the
  /// context, and the range follows it while lastSalary is the period.
  void lastSalaryChanged(Object? salaryDate) {
    updateLastSalaryDate(salaryDate);
    if (state.periodType['key'] == 'lastSalary') {
      final range = getLastSalaryRange(salaryDate as String?);
      patchFilter({'date': {'from': range['from'], 'to': range['to']}});
    }
  }

  /// checkFilterType (transactions page mount): free users only have the
  /// monthly period.
  void resetToMonthlyIfNeeded(bool isPremium) {
    if (isPremium || state.periodType['key'] == 'monthly') return;
    switchPeriodType(monthlyPeriodType());
  }
}
