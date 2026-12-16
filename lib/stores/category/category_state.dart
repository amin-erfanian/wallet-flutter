// Port of stores/category/state.js + getter.js.
// Records stay JSON Maps (like the JS objects). Getters are computed on the
// immutable state; derived providers live in category_notifier.dart.
export '../../index_db/simple_stores.dart' show Rec;
import '../../constants/adjustment_category_check.dart';
import '../../index_db/simple_stores.dart' show Rec;
import '../../utilities/frequent_categories_utilities.dart';
import '../../utilities/js_array.dart';

class CategoryState {
  const CategoryState({
    this.categories = const [],
    this.allCategories = const [],
    this.frequentCategoryIds = const {'expense': [], 'income': []},
  });

  /// Non-deleted categories (store `categories`).
  final List<Rec> categories;

  /// Everything in IndexedDB, deleted ones included (store `allCategories`).
  final List<Rec> allCategories;

  /// Ids of the most used categories per type, cached per device
  /// (read from localStorage when the store is built).
  final FrequentCategoryIds frequentCategoryIds;

  CategoryState copyWith({
    List<Rec>? categories,
    List<Rec>? allCategories,
    FrequentCategoryIds? frequentCategoryIds,
  }) =>
      CategoryState(
        categories: categories ?? this.categories,
        allCategories: allCategories ?? this.allCategories,
        frequentCategoryIds: frequentCategoryIds ?? this.frequentCategoryIds,
      );

  // ---------- getters (getter.js) ----------

  List<Rec> get sortedCategories => jsSorted(
      categories.where((c) => c['isDeleted'] != true), compareByIndex);

  static List<Rec> _tree(Iterable<Rec> source) {
    final map = <Object?, Rec>{};
    for (final cat in source) {
      map[cat['id']] = {...cat, 'subCategories': <Rec>[]};
    }
    final tree = <Rec>[];
    for (final cat in source) {
      if (cat['parentId'] != null && cat['parentId'] != '') {
        final parent = map[cat['parentId']];
        if (parent != null) {
          (parent['subCategories'] as List<Rec>).add(map[cat['id']]!);
        }
      } else {
        tree.add(map[cat['id']]!);
      }
    }
    return tree;
  }

  List<Rec> get allCategoriesTree => _tree(allCategories);

  // the adjustment categories are recorded only by balance adjustments,
  // never picked or managed by the user
  List<Rec> get categoryTree =>
      _tree(sortedCategories.where((cat) => !isAdjustmentCategory(cat['id'])).toList());

  Map<String, Rec> get categoryMap => {
        for (final cat in allCategories) '${cat['id']}': cat,
      };

  List<Rec> get expenseCategories =>
      categories.where((c) => c['type'] == 'expense').toList();

  List<Rec> get incomeCategories =>
      categories.where((c) => c['type'] == 'income').toList();

  /// The cached ids resolved to categories still in use, for a type.
  List<Rec> frequentCategories(String type) {
    final byId = {for (final c in sortedCategories) c['id']: c};
    return [
      for (final id in frequentCategoryIds[type] ?? const <String>[])
        if (byId[id] != null) byId[id]!,
    ];
  }
}
