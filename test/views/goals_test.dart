import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/composables/use_goal_savings.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:poolato/index_db/goals.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/schemas/goal_schema.dart';
import 'package:poolato/stores/goal/goal_notifier.dart';
import 'package:poolato/stores/resource/resource_notifier.dart';
import 'package:poolato/theme/app_theme.dart';
import 'package:poolato/utilities/goal_utilities.dart';
import 'package:poolato/utilities/jalaali_calculations.dart';
import 'package:poolato/views/tools/goals/goal_details.dart';
import 'package:poolato/views/tools/goals/goal_entry_form.dart';
import 'package:poolato/views/tools/goals/goals.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

bool _fontsLoaded = false;

Rec _wallet(String id, num balance, {String currency = 'تومان'}) => {
      'id': id,
      'name': 'w$id',
      'currentBalance': balance,
      'openingBalance': balance,
      'currency': currency,
      'type': 'cash',
      'icon': 'wallet',
      'color': 'blue',
      'index': 0,
      'lastModified': 1,
    };

Rec _goalInput(String title, {String date = '1410/1/1', Object target = '1,000'}) => {
      'title': title,
      'targetAmount': target,
      'currency': 'تومان',
      'date': date,
      'icon': 'wallet',
      'color': 'powder-blue',
    };

Rec _entryInput(String goalId, String source, Object amount, {String type = 'set'}) => {
      'goal': goalId,
      'type': type,
      'sourceType': 'resource',
      'source': source,
      'amount': amount,
      'note': '',
      'date': '1405/1/1',
    };

/// The app shell for a screen test: real fonts, a phone-sized view, an
/// in-memory DB with two wallets. [open] runs from a button so sheets get a
/// navigator.
Future<ProviderContainer> _mount(
  WidgetTester tester, {
  Widget? view,
  Future<Object?> Function(BuildContext context, ProviderContainer container)? open,
  Future<void> Function(ProviderContainer container)? setup,
}) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async => null,
  );
  if (!_fontsLoaded) {
    final loader = FontLoader('IranYekan')
      ..addFont(rootBundle.load('assets/fonts/iran-yekan-regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/iran-yekan-bold.ttf'));
    await loader.load();
    _fontsLoaded = true;
  }
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  LocalStorage.resetForTesting();
  await LocalStorage.init();
  setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()));
  final container = ProviderContainer();
  addTearDown(container.dispose);

  await tester.runAsync(() async {
    await dbPromise.putRecords('resources', [_wallet('a', 5000), _wallet('b', 300)]);
    await container.read(resourceProvider.notifier).getResourceList();
    await setup?.call(container);
  });

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: ToastificationWrapper(
      child: MaterialApp(
        theme: buildPoolatoTheme(isDark: false, palette: 'spring'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: view ??
                Builder(
                  builder: (context) => Center(
                    child: TextButton(
                      key: const ValueKey('open'),
                      onPressed: () => open!(context, container),
                      child: const Text('open'),
                    ),
                  ),
                ),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  if (view == null) {
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
  }
  return container;
}

Future<void> _submit(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    await tester.tap(find.byKey(ValueKey(key)));
    // the save (and the 800ms tick before closing) run on the real clock
    await Future<void>.delayed(const Duration(milliseconds: 1300));
  });
  await tester.pumpAndSettle();
}

void main() {
  group('goal utilities', () {
    test('progress is a whole percent between 0 and 100', () {
      expect(getGoalProgress(savedAmount: 250, targetAmount: 1000), 25);
      expect(getGoalProgress(savedAmount: 1, targetAmount: 3), 33);
      expect(getGoalProgress(savedAmount: 5000, targetAmount: 1000), 100);
      expect(getGoalProgress(savedAmount: -5, targetAmount: 1000), 0);
      expect(getGoalProgress(savedAmount: 10, targetAmount: 0), 0);
      expect(getGoalProgress(savedAmount: null, targetAmount: '1000'), 0);
    });

    test('remaining days and deadline texts', () {
      expect(getGoalRemainingDays('1405/1/11', today: '1405/1/1'), 10);
      expect(getGoalRemainingDays('1405/1/1', today: '1405/1/4'), -3);
      final today = getCurrentJalaaliDateTime();
      expect(formatGoalRemainingDays(today), 'امروز');
    });

    test('entry time: local HH:mm and a padded date', () {
      final created = DateTime(2026, 12, 23, 9, 5);
      expect(
        formatEntryTime({'date': '1405/8/8', 'createdAt': created.toUtc().toIso8601String()}),
        '09:05 - 1405/08/08',
      );
      expect(formatEntryTime({'date': '1405/10/2'}), '1405/10/02');
      expect(formatEntryTime({}), '');
    });

    test('schema messages', () {
      Rec goal(Map<String, dynamic> over) =>
          {'id': 'g', 'title': 't', 'targetAmount': 10, 'currency': 'تومان', 'date': '1405/1/1', ...over};
      expect(() => validateGoal(goal({'title': '  '})), throwsA(predicate((e) => '$e' == 'عنوان هدف الزامیست.')));
      expect(() => validateGoal(goal({'targetAmount': 0})),
          throwsA(predicate((e) => '$e' == 'مبلغ مورد نیاز باید بیشتر از صفر باشد.')));
      expect(() => validateGoal(goal({'targetAmount': double.nan})),
          throwsA(predicate((e) => '$e' == 'مبلغ مورد نیاز الزامیست.')));
      expect(() => validateGoal(goal({'date': ''})), throwsA(predicate((e) => '$e' == 'تاریخ هدف الزامیست.')));
      validateGoal(goal({}));

      Rec entry(Map<String, dynamic> over) => {
            'id': 'e',
            'goal': 'g',
            'type': 'set',
            'sourceType': 'resource',
            'source': 'a',
            'amount': 5,
            'date': '1405/1/1',
            ...over,
          };
      expect(() => validateGoalEntry(entry({'source': ''})),
          throwsA(predicate((e) => '$e' == 'کیف پول یا دارایی را انتخاب کنید.')));
      expect(() => validateGoalEntry(entry({'amount': -1})),
          throwsA(predicate((e) => '$e' == 'مقدار باید بیشتر از صفر باشد.')));
      validateGoalEntry(entry({}));
    });
  });

  testWidgets('goal store: create, sort by date or custom, reorder, edit', (tester) async {
    final container = await _mount(tester, view: const SizedBox());
    final store = container.read(goalProvider.notifier);
    await tester.runAsync(() async {
      await store.createGoal(_goalInput(' ماشین ', date: '1412/1/1', target: '2,500,000'));
      await store.createGoal(_goalInput('سفر', date: '1406/1/1'));
    });
    var state = container.read(goalProvider);
    expect(state.goals.first['title'], 'ماشین');
    expect(state.goals.first['targetAmount'], 2500000);
    expect(state.goals.map((g) => g['index']), [0, 1]);
    // by date: the nearest first
    expect(state.activeGoals.map((g) => g['title']), ['سفر', 'ماشین']);

    store.setSortMode('custom');
    state = container.read(goalProvider);
    expect(state.activeGoals.map((g) => g['title']), ['ماشین', 'سفر']);
    expect(LocalStorage.instance.getItem('goal-sort-mode'), 'custom');

    await tester.runAsync(() => store.reorderGoals([...container.read(goalProvider).activeGoals.reversed]));
    state = container.read(goalProvider);
    expect(state.activeGoals.map((g) => g['title']), ['سفر', 'ماشین']);
    await tester.runAsync(() async {
      final stored = await idbGetGoals();
      expect({for (final g in stored) g['title']: g['index']}, {'سفر': 0, 'ماشین': 1});
    });

    await tester.runAsync(() => store.editGoal({...state.goalById(state.goals.first['id'])!, 'targetAmount': '3,000'}));
    expect(container.read(goalProvider).goals.first['targetAmount'], 3000);
  });

  testWidgets('savings: entries set aside and free up wallet money; deleting a goal deletes its entries', (tester) async {
    final container = await _mount(tester, view: const SizedBox());
    final store = container.read(goalProvider.notifier);
    late Rec goal;
    late Rec other;
    await tester.runAsync(() async {
      goal = await store.createGoal(_goalInput('ماشین'));
      other = await store.createGoal(_goalInput('سفر'));
      await store.createGoalEntry(_entryInput(goal['id'], 'a', '400'));
      await store.createGoalEntry(_entryInput(goal['id'], 'b', 100));
      await store.createGoalEntry(_entryInput(goal['id'], 'a', 150, type: 'unset'));
      await store.createGoalEntry(_entryInput(other['id'], 'a', 1000));
    });

    final savings = container.read(goalSavingsProvider);
    const walletA = {'sourceType': 'resource', 'source': 'a'};
    expect(savings.setAsideFrom(walletA, goalId: goal['id']), 250);
    expect(savings.setAsideFrom(walletA), 1250);
    expect(savings.freeAmount(walletA), 5000 - 1250);
    expect(savings.goalSavedAmount(goal), 350);
    expect(savings.goalProgress(goal), 35);

    final sources = savings.goalSources(goal);
    // largest value first, with the legend colours in order
    expect(sources.map((s) => s.source), ['a', 'b']);
    expect(sources.map((s) => s.percent), [71, 29]);
    expect(sources.map((s) => s.color), ['sky-blue', 'banana']);
    expect(sources.first.name, 'wa');
    expect(sources.first.unit, 'تومان');

    await tester.runAsync(() => store.deleteGoal(goal));
    final state = container.read(goalProvider);
    expect(state.activeGoals.map((g) => g['title']), ['سفر']);
    expect(state.entriesOfGoal(goal['id']), isEmpty);
    expect(state.goalEntries.where((e) => e['goal'] == goal['id']).every((e) => e['isDeleted'] == true), isTrue);
    // the other goal's money is still set aside
    expect(container.read(goalSavingsProvider).freeAmount(walletA), 4000);
  });

  testWidgets('goals page: add a goal through the sheet, the summary counts it', (tester) async {
    final container = await _mount(tester, view: const GoalsView());
    // the page loads the goals from the DB on mount
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.text('اهداف مالی من'), findsOneWidget);
    expect(find.text('0 هدف فعال'), findsOneWidget);
    expect(find.textContaining('هنوز هدفی ثبت نکرده‌اید'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('goal-add')));
    await tester.pumpAndSettle();
    expect(find.text('افزودن هدف مالی'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('input-goalTitle')), 'ماشین');
    await tester.enterText(find.byKey(const ValueKey('input-targetAmount')), '۱۰۰۰۰');
    await tester.pump();
    expect(find.text('10,000'), findsOneWidget);
    // a leading zero is refused, the amount stays
    await tester.enterText(find.byKey(const ValueKey('input-targetAmount')), '010000');
    await tester.pump();
    expect(find.text('10,000'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('field-goalDate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('day-1')));
    await tester.pumpAndSettle();

    await _submit(tester, 'goal-submit');
    expect(find.text('افزودن هدف مالی'), findsNothing);
    final goals = container.read(goalProvider).activeGoals;
    expect(goals, hasLength(1));
    expect(goals.single['targetAmount'], 10000);
    expect(find.text('ماشین'), findsOneWidget);
    expect(find.text('1 هدف فعال'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
  });

  testWidgets('reached goals: hidden behind a link, out of the summary, kept in the order and in the DB', (tester) async {
    late List<Rec> goals;
    final container = await _mount(tester, view: const GoalsView(), setup: (container) async {
      final store = container.read(goalProvider.notifier);
      goals = [for (final title in ['یک', 'دو', 'سه']) await store.createGoal(_goalInput(title))];
      await store.createGoalEntry(_entryInput(goals[1]['id'], 'a', 1000));
      store.setSortMode('custom');
    });
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    // nothing is reached: no link
    expect(find.byKey(const ValueKey('goals-toggle-reached')), findsNothing);
    expect(find.text('3 هدف فعال'), findsOneWidget);
    expect(find.text('33% میانگین پیشرفت'), findsOneWidget);

    final store = container.read(goalProvider.notifier);
    await tester.runAsync(() => store.markGoalReached(goals[1], const []));
    await tester.pumpAndSettle();
    expect(find.text('دو'), findsNothing);
    expect(find.text('2 هدف فعال'), findsOneWidget);
    expect(find.text('0% میانگین پیشرفت'), findsOneWidget);
    expect(find.text('نمایش محقق‌شده‌ها (1)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('goals-toggle-reached')));
    await tester.pumpAndSettle();
    expect(find.text('دو'), findsOneWidget);
    expect(find.text('محقق شده'), findsOneWidget);

    // dragging the active ones leaves the reached one in its place
    final list = tester.widgetList<ReorderableListView>(find.byType(ReorderableListView)).first;
    await tester.runAsync(() async {
      list.onReorderItem!(1, 0);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(container.read(goalProvider).activeGoals.map((g) => g['title']), ['سه', 'دو', 'یک']);

    await tester.runAsync(() async {
      final stored = await idbGetGoals();
      expect({for (final g in stored) g['title']: g['isReached']}, {'یک': false, 'دو': true, 'سه': false});
    });
  });

  testWidgets('goal details: mark as reached and take it back', (tester) async {
    late Rec goal;
    final container = await _mount(
      tester,
      setup: (container) async {
        goal = await container.read(goalProvider.notifier).createGoal(_goalInput('ماشین'));
        await container.read(goalProvider.notifier).createGoalEntry(_entryInput(goal['id'], 'a', 1000));
      },
      open: (context, container) => Navigator.of(context).push<Object?>(MaterialPageRoute<Object?>(
        builder: (_) => Scaffold(body: GoalDetailsView(goalId: '${goal['id']}')),
      )),
    );
    bool isReached() => container.read(goalProvider).goalById(goal['id'])!['isReached'] == true;
    const walletA = {'sourceType': 'resource', 'source': 'a'};
    num free() => container.read(goalSavingsProvider).freeAmount(walletA);
    expect(isReached(), isFalse);
    expect(free(), 4000);
    expect(find.byKey(const ValueKey('goal-new-entry')), findsOneWidget);

    await _submit(tester, 'goal-toggle-reached');
    expect(isReached(), isTrue);
    expect(find.text('محقق شده'), findsOneWidget);
    expect(find.text('برگرداندن به هدف‌های فعال'), findsOneWidget);
    expect(find.byKey(const ValueKey('goal-new-entry')), findsNothing);
    // its money is free again: the history ends with an entry releasing it,
    // and what it had saved still shows
    expect(free(), 5000);
    final savings = container.read(goalSavingsProvider);
    final reached = container.read(goalProvider).goalById(goal['id']);
    expect(savings.goalSources(reached), isEmpty);
    expect(savings.goalSavedAmount(reached), 1000);
    expect(savings.goalProgress(reached), 100);
    final release = container.read(goalProvider).entriesOfGoal(goal['id']).last;
    expect([release['type'], release['amount'], release['source'], release['isRelease']], ['unset', 1000, 'a', true]);
    expect(find.text('آزاد شدن با رسیدن به هدف'), findsOneWidget);
    expect(find.textContaining('سهم منابع'), findsNothing);
    // the history can't be edited now
    await tester.tap(find.text('کنار گذاشتن'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(GoalEntryForm), findsNothing);

    await _submit(tester, 'goal-toggle-reached');
    expect(isReached(), isFalse);
    expect(free(), 4000);
    expect(container.read(goalProvider).entriesOfGoal(goal['id']), hasLength(1));
    expect(find.textContaining('سهم منابع'), findsOneWidget);
    expect(find.text('به این هدف رسیدم'), findsOneWidget);
    // the toasts
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets('goal details: the savings chart, its tooltip, and its end when the goal is reached', (tester) async {
    late Rec goal;
    final container = await _mount(
      tester,
      setup: (container) async {
        final store = container.read(goalProvider.notifier);
        goal = await store.createGoal(_goalInput('ماشین'));
      },
      open: (context, container) => Navigator.of(context).push<Object?>(MaterialPageRoute<Object?>(
        builder: (_) => Scaffold(body: GoalDetailsView(goalId: '${goal['id']}')),
      )),
    );
    final chart = find.byKey(const ValueKey('goal-chart'));
    final tooltip = find.byKey(const ValueKey('goal-chart-tooltip'));
    final hint = find.textContaining('با ثبت اولین تراکنش');
    expect(chart, findsNothing);
    expect(hint, findsOneWidget);

    // entries of one day only (today): a point in the middle
    final store = container.read(goalProvider.notifier);
    late Rec first;
    await tester.runAsync(() async {
      first = await store.createGoalEntry({..._entryInput(goal['id'], 'a', 200), 'date': getCurrentJalaaliDateTime()});
    });
    await tester.pumpAndSettle();
    expect(chart, findsOneWidget);
    expect(hint, findsNothing);
    expect(container.read(goalSavingsProvider).goalTimeline(goal), hasLength(1));
    expect(tester.takeException(), isNull);

    await tester.runAsync(() async {
      await store.editGoalEntry({...first, 'date': '1405/1/1'});
      await store.createGoalEntry({..._entryInput(goal['id'], 'b', 300), 'date': '1405/3/1'});
    });
    await tester.pumpAndSettle();
    expect(chart, findsOneWidget);
    expect(tooltip, findsNothing);

    Finder inTooltip(String text) => find.descendant(of: tooltip, matching: find.text(text));
    final box = tester.getRect(chart);
    await tester.tapAt(box.centerRight - const Offset(10, 0));
    await tester.pumpAndSettle();
    expect(inTooltip('500 تومان'), findsOneWidget);
    expect(inTooltip('wb'), findsOneWidget);
    expect(inTooltip('60%'), findsOneWidget);
    await tester.tapAt(box.centerLeft + const Offset(10, 0));
    await tester.pumpAndSettle();
    expect(inTooltip('200 تومان'), findsOneWidget);
    expect(inTooltip('wb'), findsNothing);
    expect(tester.getRect(tooltip).left, greaterThanOrEqualTo(box.left));
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(tooltip, findsNothing);

    await _submit(tester, 'goal-toggle-reached');
    expect(chart, findsOneWidget);
    final timeline = container
        .read(goalSavingsProvider)
        .goalTimeline(container.read(goalProvider).goalById(goal['id']));
    expect(timeline.last.isReached, isTrue);
    expect(timeline.last.total, 500);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets('a new currency converts what the entries were worth', (tester) async {
    final container = await _mount(tester, view: const SizedBox());
    final store = container.read(goalProvider.notifier);
    await tester.runAsync(() async {
      final goal = await store.createGoal(_goalInput('ماشین'));
      await store.createGoalEntry({..._entryInput(goal['id'], 'a', 200), 'valueAtTime': 200});
      await store.createGoalEntry({..._entryInput(goal['id'], 'b', 5), 'valueAtTime': null});
      await store.convertGoalEntryValues(goal['id'], 10);
    });
    expect(container.read(goalProvider).goalEntries.map((e) => e['valueAtTime']), [2000, null]);
  });

  testWidgets('entry form: pick a wallet, an amount over what is free is refused, then set aside', (tester) async {
    late Rec goal;
    final container = await _mount(
      tester,
      setup: (container) async {
        goal = await container.read(goalProvider.notifier).createGoal(_goalInput('ماشین'));
      },
      open: (context, container) => showGoalEntryForm(context, goal: goal),
    );
    expect(find.text('ثبت تراکنش هدف'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('field-goalEntrySource')));
    await tester.pumpAndSettle();
    expect(find.text('کنار گذاشتن از'), findsWidgets);
    expect(find.text('آزاد: 300 تومان'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('goal-source-b')));
    await tester.pumpAndSettle();
    expect(find.text('wb'), findsOneWidget);
    expect(find.text('آزاد برای کنار گذاشتن: 300 تومان'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('input-goalEntryAmount')), '500');
    await tester.pump();
    expect(find.text('بیشتر از مقدار آزاد این منبع است.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('input-goalEntryAmount')), '250');
    await tester.pump();
    expect(find.text('معادل 250 تومان'), findsOneWidget);
    await _submit(tester, 'goal-entry-submit');

    final entries = container.read(goalProvider).entriesOfGoal(goal['id']);
    expect(entries, hasLength(1));
    expect(entries.single['amount'], 250);
    expect(entries.single['valueAtTime'], 250);
    expect(container.read(goalSavingsProvider).goalProgress(goal), 25);
  });
}
