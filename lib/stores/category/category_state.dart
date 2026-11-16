// Port of stores/category/state.js + getter.js.
// Records stay JSON Maps (like the JS objects). Getters are computed on the
// immutable state; derived providers live in category_notifier.dart.
export '../../index_db/simple_stores.dart' show Rec;
import '../../index_db/simple_stores.dart' show Rec;
import '../../utilities/js_array.dart';


class CategoryState {
  const CategoryState({this.categories = const [], this.allCategories = const []});

  /// Non-deleted categories (store `categories`).
  final List<Rec> categories;

  /// Everything in IndexedDB, deleted ones included (store `allCategories`).
  final List<Rec> allCategories;

  CategoryState copyWith({List<Rec>? categories, List<Rec>? allCategories}) =>
      CategoryState(
        categories: categories ?? this.categories,
        allCategories: allCategories ?? this.allCategories,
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

  List<Rec> get categoryTree => _tree(sortedCategories);

  Map<String, Rec> get categoryMap => {
        for (final cat in allCategories) '${cat['id']}': cat,
      };

  List<Rec> get expenseCategories =>
      categories.where((c) => c['type'] == 'expense').toList();

  List<Rec> get incomeCategories =>
      categories.where((c) => c['type'] == 'income').toList();
}
