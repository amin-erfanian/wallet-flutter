// Port of stores/category/actions.js (Pinia store `category`).
// Same action names, same toasts and thrown errors.
//
// Ported quirks:
// - editCategory: when the user's default category changes type,
//   `userStore.setDefaults({ key: defaultCategory.type })` has no `value`, so
//   the old type's default becomes undefined (cleared). Same here (null).
// - The duplicate checks throw `new Error({ message })` (message is
//   "[object Object]" in JS); callers only rely on the toast.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/adjustment_category_check.dart';
import '../../index_db/simple_stores.dart';
import '../../index_db/transactions.dart' show idbGetTransactions;
import '../../libs/object_id.dart';
import '../../modules/event_bus/event_bus.dart';
import '../../plugins/toast/toast.dart';
import '../../schemas/category_schema.dart';
import '../../services/category_service.dart' as category_service;
import '../../utilities/error_reporter.dart';
import '../../utilities/frequent_categories_utilities.dart';
import '../../utilities/is_premium_user_utilities.dart';
import '../../utilities/user_facing_error.dart';
import '../user/user_notifier.dart';
import 'category_state.dart';

export 'category_state.dart';

final categoryProvider =
    NotifierProvider<CategoryNotifier, CategoryState>(CategoryNotifier.new);

/// Called after a category is edited, with the edited category
/// (transactionStore.updateTransactionsOnCategoryEdition). The transaction
/// store sets it in Phase 5.
typedef CategoryEditedHook = Future<void> Function(Rec category);

class CategoryNotifier extends Notifier<CategoryState> {
  static CategoryEditedHook? onCategoryEdited;

  @override
  CategoryState build() =>
      CategoryState(frequentCategoryIds: readFrequentCategoryIds());

  Future<List<Rec>> getServerCategories() async {
    try {
      final res = await category_service.getCategories();
      return [for (final c in (res as List? ?? const [])) Map<String, dynamic>.from(c as Map)];
    } catch (error) {
      debugPrint('Server sync failed: $error');
      rethrow;
    }
  }

  Future<dynamic> insertManyCategoriesIntoServer(List<Rec> categories) async {
    try {
      return await category_service.insertManyCategoriesIntoServer(categories);
    } catch (error) {
      debugPrint('Server sync failed: $error');
      rethrow;
    }
  }

  Future<void> getCategories() async {
    await getAllCategories();
    state = state.copyWith(
      categories: state.allCategories.where((c) => c['isDeleted'] != true).toList(),
    );
  }

  Future<void> getAllCategories() async {
    state = state.copyWith(allCategories: await idbGetCategories());
  }

  bool _isDuplicate(Rec category, {bool excludeSelf = false}) {
    final hasParent = category['parentId'] != null && category['parentId'] != '';
    return state.categories.any((c) {
      if (excludeSelf && c['id'] == category['id']) return false;
      if (hasParent) {
        return category['parentId'] == c['parentId'] &&
            c['name'] == category['name'] &&
            c['type'] == category['type'];
      }
      final cHasParent = c['parentId'] != null && c['parentId'] != '';
      return !cHasParent && c['name'] == category['name'] && c['type'] == category['type'];
    });
  }

  Future<Rec> addCategory(Rec category) async {
    final parentId = category['parentId'];

    // only sub categories are premium: a head category must not depend on
    // the premium check succeeding on the device
    if (parentId != null && parentId != '' && !(await isPremiumUser())) {
      eventBus.publish(AppEvents.premiumPurchase, 'sub-category');
      throw const PremiumPurchaseError();
    }

    final categoryId = ObjectId();
    final userId = ref.read(userProvider).get<String>('id');

    if (_isDuplicate(category)) {
      toast.error('دسته‌بندی تکراری است.');
      throw const UserFacingException('دسته‌بندی تکراری است.');
    }

    final newCategory = <String, dynamic>{
      'id': categoryId.toHexString(),
      'user': userId,
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      ...category,
      // at the end of its siblings: the head categories of its type, or the
      // sub categories of its parent
      'index': getNextSiblingIndex(category),
      'canDelete': true,
    };

    try {
      validateCategory(newCategory);
    } on SchemaValidationError catch (error) {
      toast.error(error.message);
      rethrow;
    }

    try {
      await idbStoreCategory(newCategory);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'addCategory', 'stage': 'idbStoreCategory'});
      rethrow;
    }
    state = state.copyWith(categories: [...state.categories, newCategory]);
    return newCategory;
  }

  int getNextSiblingIndex(Rec category) {
    final type = category['type'];
    final parentId = category['parentId'];
    var next = 0; // Math.max(-1, ...indexes) + 1
    for (final c in state.categories) {
      if (c['type'] != type || c['parentId'] != parentId) continue;
      final index = c['index'];
      // JS: Math.max over `c.index ?? -1`
      final value = index is num ? index : -1;
      if (value + 1 > next) next = (value + 1).toInt();
    }
    return next;
  }

  /// Saves the order of sibling categories (as shown) as their indexes. Only
  /// the moved ones are written, so only they are synced.
  Future<void> reorderCategories(List<Rec> orderedCategories) async {
    final lastModified = DateTime.now().millisecondsSinceEpoch;
    final reorderedCategories = <Object?, Rec>{};
    for (var index = 0; index < orderedCategories.length; index++) {
      final id = orderedCategories[index]['id'];
      // the stored record, not the tree node with its subCategories
      Rec? category;
      for (final c in state.categories) {
        if (c['id'] == id) {
          category = c;
          break;
        }
      }
      if (category == null || category['index'] == index) continue;
      reorderedCategories[id] = {...category, 'index': index, 'lastModified': lastModified};
    }
    if (reorderedCategories.isEmpty) return;

    try {
      await idbUpdateCategories(reorderedCategories.values.toList());
      state = state.copyWith(categories: [
        for (final c in state.categories) reorderedCategories[c['id']] ?? c,
      ]);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'reorderCategories'});
      rethrow;
    }
  }

  Future<void> editCategory(Rec category, Rec oldCategory) async {
    final defaultCategory = getUserDefaultCategory(oldCategory['type'] as String?);

    final edited = Map<String, dynamic>.from(category)..remove('subCategories');
    final newCategory = {
      ...edited,
      'lastModified': DateTime.now().millisecondsSinceEpoch,
    };

    if (_isDuplicate(edited, excludeSelf: true)) {
      toast.error('دسته‌بندی تکراری است.');
      throw const UserFacingException('دسته‌بندی تکراری است.');
    }

    try {
      validateCategory(newCategory);
    } on SchemaValidationError catch (error) {
      toast.error(error.message);
      rethrow;
    }

    await idbUpdateCategory(newCategory);
    await onCategoryEdited?.call(edited);
    if (defaultCategory != null && defaultCategory['id'] == newCategory['id']) {
      if (newCategory['type'] != defaultCategory['type']) {
        ref.read(userProvider.notifier).setDefaults(defaultCategory['type'] as String, null);
      }
    }

    state = state.copyWith(
      categories: [
        for (final c in state.categories) newCategory['id'] != c['id'] ? c : newCategory,
      ],
    );
  }

  Future<void> deleteCategory(Rec category) async {
    final defaultCategory = getUserDefaultCategory(category['type'] as String?);

    final toDelete = Map<String, dynamic>.from(category)..remove('subCategories');
    await idbUpdateCategory({
      ...toDelete,
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'isDeleted': true,
    });

    if (defaultCategory != null && defaultCategory['id'] == category['id']) {
      ref.read(userProvider.notifier).setDefaults(category['type'] as String, null);
    }

    await getCategories();
  }

  /// Recalculated from the stored transactions, so edits, deletions and
  /// synced transactions are counted too.
  Future<void> refreshFrequentCategories() async {
    // categories not loaded yet: keep the cached ones instead of clearing them
    final sorted = state.sortedCategories;
    if (sorted.isEmpty) return;

    try {
      final transactions = await idbGetTransactions();
      final categoryIds = {
        for (final c in sorted)
          if (c['id'] is String && !isAdjustmentCategory(c['id'])) c['id'] as String,
      };
      final frequentCategoryIds = calculateFrequentCategoryIds(transactions, categoryIds);
      state = state.copyWith(frequentCategoryIds: frequentCategoryIds);
      writeFrequentCategoryIds(frequentCategoryIds);
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'refreshFrequentCategories'});
    }
  }

  Rec? getUserDefaultCategory(String? categoryType) {
    final user = ref.read(userProvider);
    final defaultCategoryId =
        categoryType == 'expense' ? user.get<String>('expense') : user.get<String>('income');
    for (final c in state.sortedCategories) {
      if (c['id'] == defaultCategoryId) return c;
    }
    return null;
  }
}
