import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/index_db/simple_stores.dart';
import 'package:poolato/libs/object_id.dart';
import 'package:poolato/modules/event_bus/event_bus.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/stores/category/category_notifier.dart';
import 'package:poolato/stores/user/user_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

Future<ProviderContainer> _setup(WidgetTester tester) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async => null,
  );
  SharedPreferences.setMockInitialValues({});
  LocalStorage.resetForTesting();
  await LocalStorage.init();
  setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()));
  // toasts need a ToastificationWrapper
  await tester.pumpWidget(const ToastificationWrapper(
    child: MaterialApp(home: SizedBox()),
  ));
  final container = ProviderContainer();
  addTearDown(container.dispose);
  return container;
}

Future<void> _drainToasts(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  test('ObjectId is 24 hex chars, unique, time-prefixed', () {
    final a = ObjectId().toHexString();
    final b = ObjectId().toHexString();
    expect(ObjectId.isValid(a), isTrue);
    expect(a, isNot(b));
    final seconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    expect((int.parse(a.substring(0, 8), radix: 16) - seconds).abs() <= 1, isTrue);
  });

  testWidgets('loads seeded categories, adds, rejects duplicates, deletes',
      (tester) async {
    final container = await _setup(tester);
    final store = container.read(categoryProvider.notifier);

    await tester.runAsync(store.getCategories);
    final seeded = container.read(categoryProvider);
    expect(seeded.categories, isNotEmpty);
    final expenseCount = seeded.expenseCategories.length;
    // at the end of the expense head categories (the permanent adjustment
    // category sits at index 99)
    final nextIndex = [
          for (final c in seeded.categories)
            if (c['type'] == 'expense' && c['parentId'] == null) c['index'] as int,
        ].reduce((a, b) => a > b ? a : b) +
        1;

    late Rec added;
    await tester.runAsync(() async {
      added = await store.addCategory({
        'name': 'تست',
        'type': 'expense',
        'icon': 'food',
        'color': '#ff0000',
      });
    });
    expect(ObjectId.isValid(added['id'] as String), isTrue);
    expect(added['index'], nextIndex);
    expect(added['canDelete'], true);
    expect(container.read(categoryProvider).expenseCategories.length,
        expenseCount + 1);
    expect(await tester.runAsync(() => idbGetCategoryById(added['id'] as String)),
        isNotNull);

    // duplicate (same name/type, no parent)
    Object? error;
    await tester.runAsync(() async {
      try {
        await store.addCategory({
          'name': 'تست',
          'type': 'expense',
          'icon': 'food',
          'color': '#ff0000',
        });
      } catch (e) {
        error = e;
      }
    });
    expect(error.toString(), contains('دسته‌بندی تکراری است.'));

    // delete clears the user's default when it was this category
    container.read(userProvider.notifier).setDefaults('expense', added['id']);
    await tester.runAsync(() => store.deleteCategory(added));
    expect(container.read(userProvider).get<String>('expense'), isNull);
    expect(
      container.read(categoryProvider).categories.any((c) => c['id'] == added['id']),
      isFalse,
    );
    final stored = await tester.runAsync(() => idbGetCategoryById(added['id'] as String));
    expect(stored!['isDeleted'], true);

    await _drainToasts(tester);
  });

  testWidgets('sub-category for a free user opens the paywall', (tester) async {
    final container = await _setup(tester);
    final store = container.read(categoryProvider.notifier);
    Object? published;
    final sub = eventBus.subscribeOn(AppEvents.premiumPurchase, (m) => published = m);
    addTearDown(sub.unsubscribe);

    Object? error;
    await tester.runAsync(() async {
      try {
        await store.addCategory({
          'name': 'زیر',
          'type': 'expense',
          'icon': 'food',
          'color': '#ff0000',
          'parentId': 'abc',
        });
      } catch (e) {
        error = e;
      }
    });
    expect(error, isA<PremiumPurchaseError>());
    expect(published, 'sub-category');
  });

  test('category tree groups sub-categories under their parent', () {
    const state = CategoryState(categories: [
      {'id': 'p', 'type': 'expense', 'index': 1},
      {'id': 'c', 'type': 'expense', 'index': 0, 'parentId': 'p'},
      {'id': 'q', 'type': 'income', 'index': 0},
      {'id': 'x', 'type': 'income', 'index': 2, 'isDeleted': true},
    ]);
    expect(state.sortedCategories.map((c) => c['id']), ['c', 'q', 'p']);
    final tree = state.categoryTree;
    expect(tree.map((c) => c['id']), ['q', 'p']);
    expect((tree[1]['subCategories'] as List).single['id'], 'c');
  });

  test('category tree leaves out the adjustment categories', () {
    const state = CategoryState(categories: [
      {'id': 'p', 'type': 'expense', 'index': 0},
      {'id': '680298af63628334c8873e01', 'type': 'expense', 'index': 99},
      {'id': '680298af63628334c8873e02', 'type': 'income', 'index': 99},
    ]);
    expect(state.categoryTree.map((c) => c['id']), ['p']);
    expect(state.sortedCategories, hasLength(3));
  });

  testWidgets('next sibling index, reorder writes only the moved ones',
      (tester) async {
    final container = await _setup(tester);
    final store = container.read(categoryProvider.notifier);
    store.state = const CategoryState(categories: [
      {'id': 'a', 'type': 'expense', 'index': 0, 'parentId': null},
      {'id': 'b', 'type': 'expense', 'index': 1, 'parentId': null},
      {'id': 'c', 'type': 'expense', 'index': 2, 'parentId': null},
      {'id': 's1', 'type': 'expense', 'index': 4, 'parentId': 'a'},
      {'id': 'i', 'type': 'income', 'parentId': null},
    ]);
    expect(store.getNextSiblingIndex({'type': 'expense', 'parentId': null}), 3);
    expect(store.getNextSiblingIndex({'type': 'expense', 'parentId': 'a'}), 5);
    expect(store.getNextSiblingIndex({'type': 'expense', 'parentId': 'b'}), 0);
    // a missing index counts as -1
    expect(store.getNextSiblingIndex({'type': 'income', 'parentId': null}), 0);

    // tree nodes as shown: c moved to the top
    await tester.runAsync(() => store.reorderCategories([
          {'id': 'c', 'subCategories': []},
          {'id': 'a', 'subCategories': []},
          {'id': 'b', 'subCategories': []},
        ]));
    final byId = {for (final c in container.read(categoryProvider).categories) c['id']: c};
    expect([byId['c']!['index'], byId['a']!['index'], byId['b']!['index']], [0, 1, 2]);
    expect(byId['c']!.containsKey('subCategories'), isFalse);
    expect(byId['s1']!['lastModified'], isNull);

    final stored = await tester.runAsync(idbGetCategories);
    // only the moved ones were written (the rest of the DB is the seed)
    expect(
      stored!.map((c) => c['id']).where({'a', 'b', 'c', 's1', 'i'}.contains).toSet(),
      {'c', 'a', 'b'},
    );
  });

  testWidgets('frequent categories: recalculated from the transactions, cached',
      (tester) async {
    final container = await _setup(tester);
    final store = container.read(categoryProvider.notifier);
    await tester.runAsync(store.getCategories);
    final expense = container
        .read(categoryProvider)
        .sortedCategories
        .where((c) => c['type'] == 'expense' && c['canDelete'] != false)
        .take(2)
        .toList();
    expect(expense, hasLength(2));

    await tester.runAsync(() => idbPutMany('transactions', [
          for (var i = 0; i < 3; i++)
            {'id': 't$i', 'type': 'expense', 'category': expense[1]['id'], 'date': '1405/9/1'},
          {'id': 't9', 'type': 'expense', 'category': expense[0]['id'], 'date': '1405/9/1'},
          // the adjustment category is never offered
          {'id': 'adj', 'type': 'expense', 'category': '680298af63628334c8873e01', 'date': '1405/9/1'},
        ]));
    await tester.runAsync(store.refreshFrequentCategories);

    final state = container.read(categoryProvider);
    expect(state.frequentCategoryIds['expense'], [expense[1]['id'], expense[0]['id']]);
    expect(state.frequentCategories('expense').map((c) => c['id']),
        [expense[1]['id'], expense[0]['id']]);
    expect(state.frequentCategories('income'), isEmpty);
    expect(localStorage.getItem('frequent-categories'), contains(expense[1]['id'] as String));
  });
}
