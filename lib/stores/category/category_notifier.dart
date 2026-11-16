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

import '../../index_db/simple_stores.dart';
import '../../libs/object_id.dart';
import '../../modules/event_bus/event_bus.dart';
import '../../plugins/toast/toast.dart';
import '../../schemas/category_schema.dart';
import '../../services/category_service.dart' as category_service;
import '../../utilities/error_reporter.dart';
import '../../utilities/is_premium_user_utilities.dart';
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
  CategoryState build() => const CategoryState();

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

    final isPremium = await isPremiumUser();
    if (parentId != null && parentId != '' && !isPremium) {
      eventBus.publish(AppEvents.premiumPurchase, 'sub-category');
      throw const PremiumPurchaseError();
    }

    final categoryId = ObjectId();
    final userId = ref.read(userProvider).get<String>('id');

    if (_isDuplicate(category)) {
      toast.error('دسته‌بندی تکراری است.');
      throw Exception('دسته‌بندی تکراری است.');
    }

    final lastIndex = category['type'] == 'income'
        ? state.incomeCategories.length
        : state.expenseCategories.length;

    final newCategory = <String, dynamic>{
      'id': categoryId.toHexString(),
      'user': userId,
      'lastModified': DateTime.now().millisecondsSinceEpoch,
      'index': lastIndex,
      ...category,
      'canDelete': true,
    };

    try {
      validateCategory(newCategory);
    } on SchemaValidationError catch (error) {
      toast.error(error.message);
      rethrow;
    }

    await idbStoreCategory(newCategory);
    state = state.copyWith(categories: [...state.categories, newCategory]);
    return newCategory;
  }

  Future<void> reorderCategories(List<Rec> sortedCategories) async {
    try {
      await Future.wait(sortedCategories.map((category) async {
        final newCategory = {
          ...category,
          'subCategories': <Rec>[],
          'lastModified': DateTime.now().millisecondsSinceEpoch,
        };
        await idbUpdateCategory(newCategory);
      }));
    } catch (error, stack) {
      reportError(error, stackTrace: stack, context: {'where': 'actions.js:126'});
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
      throw Exception('دسته‌بندی تکراری است.');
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
