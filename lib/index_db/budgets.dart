// Port of indexDB/budgets.js (same function names). A budget is stored with
// its category id ('all' for every expense); the populated reads put the
// category record (or the static "all" one) in its place.
import 'database_provider.dart';
import 'simple_stores.dart';

const Rec _staticAllCategory = {'id': 'all', 'name': 'همه دسته‌بندی‌ها'};

Future<Rec?> idbGetBudgetById(String? budgetId) => dbPromise.getRecord('budgets', budgetId);

Future<List<Rec>> idbGetRawBudgets() => dbPromise.getAllRecords('budgets');

Future<Rec?> _populatedCategory(Object? category) =>
    category == 'all' ? Future.value(_staticAllCategory) : idbGetCategoryById(category as String?);

Future<List<Rec>> idbGetBudgets() async {
  final allBudgets = await dbPromise.getAllRecords('budgets');
  return [
    for (final budget in allBudgets)
      // the list's own "all" name has a space before ها, like the JS
      if (budget['category'] == 'all')
        {...budget, 'category': {'id': 'all', 'name': 'همه دسته‌بندی ها'}}
      else
        {...budget, 'category': await idbGetCategoryById(budget['category'] as String?)},
  ];
}

/// Adds the budget only when its id is new; returns it populated.
Future<Rec> idbStoreBudget(Rec budget) async {
  await dbPromise.transaction(() async {
    final existing = await dbPromise.getRecord('budgets', budget['id']);
    if (existing == null) await dbPromise.putRecord('budgets', budget);
  });
  return {...budget, 'category': await _populatedCategory(budget['category'])};
}

Future<Rec> idbUpdateBudget(Rec budget) async {
  await dbPromise.putRecord('budgets', budget);
  return {...budget, 'category': await _populatedCategory(budget['category'])};
}

Future<void> idbDeleteBudget(String budgetId) => dbPromise.deleteRecord('budgets', budgetId);
