// Port of stores/budget-filter/{state,getters,actions}.js (Pinia store
// `budgetFilter`, persisted to localStorage 'budgetFilter'). Monthly only:
// the period strip moves it a month at a time.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../modules/storage_manager/local_storage.dart';
import '../../utilities/jalaali_calculations.dart';
import '../../utilities/js_values.dart';
import '../../utilities/period_context_manager.dart';
import '../filter/filter_notifier.dart';

const String _storageKey = 'budgetFilter';

int _int(Object? v) => jsNumber(v).isNaN ? 0 : jsNumber(v).toInt();

Map<String, dynamic> initialBudgetFilterState() {
  final now = parseJalaaliDate(getCurrentJalaaliDateTime())!;
  return {
    'version': 1,
    'budgetFilter': {
      'periodType': monthlyPeriodType(),
      'date': {'from': '', 'to': ''},
    },
    // Budget-specific period contexts (monthly only)
    'periodContexts': {
      'contextYear': now.jy,
      'monthlyContext': {'month': now.jm, 'startDayOffset': 0},
    },
  };
}

class BudgetFilterState {
  const BudgetFilterState(this.data);

  final Map<String, dynamic> data;

  Map<String, dynamic> get budgetFilter => Map<String, dynamic>.from(data['budgetFilter'] as Map);
  Map<String, dynamic> get periodType => Map<String, dynamic>.from(budgetFilter['periodType'] as Map);
  Map<String, dynamic> get date => Map<String, dynamic>.from(budgetFilter['date'] as Map);
  Map<String, dynamic> get periodContexts => Map<String, dynamic>.from(data['periodContexts'] as Map);

  int get _startDay {
    final startDay = periodType['startDay'];
    return startDay is Map ? _int(startDay['value']) : 0;
  }

  /// getters.js currentDateRange (always monthly).
  DateRangeMap currentDateRange() {
    final contexts = periodContexts;
    return getMonthlyDateRange(
        _int(contexts['contextYear']), _int((contexts['monthlyContext'] as Map)['month']), _startDay);
  }
}

final budgetFilterProvider = NotifierProvider<BudgetFilterNotifier, BudgetFilterState>(BudgetFilterNotifier.new);

class BudgetFilterNotifier extends Notifier<BudgetFilterState> implements PeriodStore {
  @override
  BudgetFilterState build() {
    var data = initialBudgetFilterState();
    try {
      final raw = localStorage.getItem(_storageKey);
      if (raw != null) data = {...data, ...Map<String, dynamic>.from(jsonDecode(raw) as Map)};
    } catch (_) {
      // a broken stored state starts over
    }
    return BudgetFilterState(data);
  }

  void _update(void Function(Map<String, dynamic> data) edit) {
    final data = Map<String, dynamic>.from(jsonDecode(jsonEncode(state.data)) as Map);
    edit(data);
    state = BudgetFilterState(data);
    try {
      localStorage.setItem(_storageKey, jsonEncode(data));
    } catch (_) {
      // Storage unavailable: the filter lasts until the app restarts
    }
  }

  Map<String, dynamic> _filterOf(Map<String, dynamic> data) => data['budgetFilter'] as Map<String, dynamic>;
  Map<String, dynamic> _contextsOf(Map<String, dynamic> data) => data['periodContexts'] as Map<String, dynamic>;

  int _startDayOf(Map<String, dynamic> data) {
    final startDay = (_filterOf(data)['periodType'] as Map)['startDay'];
    return startDay is Map ? _int(startDay['value']) : 0;
  }

  DateRangeMap _rangeOf(Map<String, dynamic> data) {
    final contexts = _contextsOf(data);
    return getMonthlyDateRange(
        _int(contexts['contextYear']), _int((contexts['monthlyContext'] as Map)['month']), _startDayOf(data));
  }

  @override
  Map<String, dynamic> get periodFilter => state.budgetFilter;

  void setBudgetFilter(Map<String, dynamic> value) =>
      _update((data) => data['budgetFilter'] = Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map));

  @override
  void shiftMonthly(String direction) => _update((data) {
        final contexts = _contextsOf(data);
        final next = shiftMonthlyContext(
            _int(contexts['contextYear']), _int((contexts['monthlyContext'] as Map)['month']), direction);
        contexts['contextYear'] = next.year;
        (contexts['monthlyContext'] as Map)['month'] = next.month;
        _filterOf(data)['date'] = _rangeOf(data);
      });

  // monthly only
  @override
  void shiftWeekly(String direction) {}
  @override
  void shiftYearly(String direction) {}

  void updateMonthInContext(int month) => _update((data) {
        (_contextsOf(data)['monthlyContext'] as Map)['month'] = month;
        _filterOf(data)['date'] = _rangeOf(data);
      });

  void updateContextYear(int year) => _update((data) {
        _contextsOf(data)['contextYear'] = year;
        _filterOf(data)['date'] = _rangeOf(data);
      });

  /// initializePeriodContexts (the budget page's mount): the date follows the context.
  void initializePeriodContexts() => _update((data) => _filterOf(data)['date'] = _rangeOf(data));

  /// The budget settings: a new period type (its start day) and the range it
  /// gives (the budget page's periodType watcher with getPeriodTypeFilterRange).
  void setPeriodType(Map<String, dynamic> periodType) => _update((data) {
        _filterOf(data)['periodType'] = Map<String, dynamic>.from(jsonDecode(jsonEncode(periodType)) as Map);
        final date = _filterOf(data)['date'] as Map;
        final context = parseJalaaliDate(date['from'] as String?) ?? parseJalaaliDate(getCurrentJalaaliDateTime())!;
        _filterOf(data)['date'] = getMonthlyDateRange(context.jy, context.jm, _startDayOf(data));
      });
}
