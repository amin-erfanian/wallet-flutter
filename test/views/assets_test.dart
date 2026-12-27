// Phase 12 in the real app: the assets and rates pages, their sheets and the
// two dashboard widgets open without a layout or lifecycle error on a usual
// and on a small phone, and their main flows work.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/composables/use_goal_savings.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/stores/assets/assets_notifier.dart';
import 'package:poolato/stores/goal/goal_notifier.dart';
import 'package:poolato/stores/user/user_notifier.dart';
import 'package:toastification/toastification.dart';

import '../support/app_harness.dart';

const _long = 'صندوق سرمایه‌گذاری قابل معامله با یک نام خیلی خیلی طولانی که جا نمی‌شود';

Future<ProviderContainer> _bootSeeded(WidgetTester tester, Size size, {int assets = 2, bool hasRates = true}) async {
  final container = await bootApp(tester, size);
  await tester.runAsync(() async {
    if (hasRates) {
      await dbPromise.putRecords('assets-value', [
        for (final (key, name, unit, category, price, usdt, change) in [
          ('USD', 'دلار', 'دلار', 'currency', 100000, 1.0, 1.2),
          ('GOLD', 'طلای ۱۸ عیار', 'گرم', 'gold', 9876543, 98.7, -0.4),
          ('BTC', _long, 'بیت‌کوین', 'crypto', 123456789012, 98765.4321, 0),
          for (var i = 0; i < 40; i++) ('S$i', 'سهم $i', 'سهم', 'tehran_stock_exchange', 100 + i, 0, 0.1),
        ])
          {
            'key': key,
            'name': name,
            'unit': unit,
            'category': category,
            'priceInIRT': price,
            'priceInUSDT': usdt,
            'change24h': change,
          },
        {
          'key': 'user_favorites',
          'favoriteKeys': ['USD', 'BTC'],
        },
      ]);
      await dbPromise.putRecord('custom-assets-value',
          {'key': 'CUSTOM-1', 'name': 'خانه', 'priceInIRT': 5000, 'isDeleted': false, 'lastModified': 1});
    }
    await dbPromise.putRecords('assets', [
      for (final (i, (key, count)) in [('BTC', 1234.56789), ('USD', 100), ('CUSTOM-1', 2)].take(assets).indexed)
        {'id': 'a$i', 'key': key, 'title': '', 'count': count, 'index': i, 'isDeleted': false, 'lastModified': 1},
    ]);
    await dbPromise.putRecords('asset-transactions', [
      for (final (id, key, type, size, price, days, note) in [
        ('t1', 'USD', 'buy', 150, 90000, -9, 'خرید از صرافی'),
        ('t2', 'USD', 'sell', 50, 95000, -2, _long),
        ('t3', 'BTC', 'buy', 1234.56789, 123456789012, 0, ''),
      ])
        {
          'id': id,
          'assetValueKey': key,
          'type': type,
          'size': size,
          'priceAt': price,
          'date': daysFromNow(days),
          'description': note,
          'isDeleted': false,
          'lastModified': 1,
          'createdAt': '2026-01-01T00:00:00.000Z',
        },
    ]);
    final store = container.read(assetsProvider.notifier);
    await store.loadLocalAssetValues();
    await store.getAssets();
    await store.getAssetTransactions();
  });
  await tester.pumpAndSettle();
  return container;
}

/// The pages load their data when they open, on the real clock.
Future<void> _go(WidgetTester tester, String path) async {
  await tester.runAsync(() async {
    routerOf(tester).go(path);
    await tester.pump();
    await Future<void>.delayed(const Duration(milliseconds: 60));
  });
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: path);
}

Future<void> _closeSheet(WidgetTester tester, Finder inside) async {
  Navigator.of(tester.element(inside.first)).pop();
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

// they cover the page's top, and their timers run on the real clock
Future<void> _drainToasts(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 600));
  toastification.dismissAll();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

Finder _input(String key) => find.descendant(of: byKey(key), matching: find.byType(EditableText));

double _top(WidgetTester tester, String key) => tester.getTopLeft(byKey(key)).dy;

void main() {
  for (final (name, size) in [('usual', usualPhone), ('small', smallPhone)]) {
    testWidgets('every page of phase 12 opens and scrolls ($name phone)', (tester) async {
      final container = await _bootSeeded(tester, size);
      await _go(tester, '/');
      expect(byKey('dashboard-asset-a0'), findsOneWidget);
      expect(byKey('dashboard-currency-BTC'), findsOneWidget);
      await scrollThrough(tester);
      expect(tester.takeException(), isNull, reason: 'dashboard scrolled');

      for (final path in [
        '/tools/assets',
        '/tools/assets/USD',
        '/tools/assets/BTC',
        '/tools/assets/none',
        '/tools/currency',
      ]) {
        await _go(tester, path);
        await scrollThrough(tester);
        expect(tester.takeException(), isNull, reason: '$path scrolled');
      }
      await endApp(tester, container);
    });

    testWidgets('the sheets of phase 12 open ($name phone)', (tester) async {
      final container = await _bootSeeded(tester, size);

      Future<void> sheet(String path, String opener, String shows) async {
        await _go(tester, path);
        await tapOn(tester, byKey(opener));
        expect(tester.takeException(), isNull, reason: '$path $opener');
        expect(byKey(shows), findsWidgets, reason: '$path $opener');
        await scrollThrough(tester, sheet: true);
        expect(tester.takeException(), isNull, reason: '$path $opener scrolled');
        await _closeSheet(tester, byKey(shows));
      }

      await sheet('/tools/assets', 'assets-header-add', 'asset-submit');
      await sheet('/tools/assets/BTC', 'asset-trade', 'asset-submit');
      await sheet('/tools/assets/BTC', 'asset-tx-t3', 'asset-delete');
      await sheet('/tools/assets/USD', 'asset-detail-menu', 'asset-menu-delete');

      // the pickers over the form, with the keyboard
      await _go(tester, '/tools/assets');
      await tapOn(tester, byKey('assets-add-card'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 800);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'keyboard');
      await tapOn(tester, byKey('asset-type'));
      expect(byKey('asset-selection'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'picker with keyboard');
      await tapOn(tester, byKey('favorite-USD'));
      await tapOn(tester, byKey('asset-unit-price'));
      expect(byKey('unit-price-submit'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'price with keyboard');
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await _closeSheet(tester, byKey('unit-price-submit'));
      await _closeSheet(tester, byKey('asset-submit'));
      await endApp(tester, container);
    });

    testWidgets('without premium, two of three assets are kept active ($name phone)', (tester) async {
      final container = await _bootSeeded(tester, size, assets: 3);
      await _go(tester, '/tools/assets');
      expect(byKey('active-assets-submit'), findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final id in ['a1', 'a2', 'a0']) {
        await tapOn(tester, byKey('active-asset-$id'));
      }
      expect(tester.takeException(), isNull);
      await saveWith(tester, byKey('active-assets-submit'));
      expect(byKey('active-assets-submit'), findsNothing);
      final active = {for (final a in container.read(assetsProvider).myAssets) a['id']: a['isActive']};
      expect(active, {'a0': false, 'a1': true, 'a2': true});
      expect(_top(tester, 'asset-CUSTOM-1'), lessThan(_top(tester, 'asset-BTC')));

      // not asked again; the inactive one asks for premium
      await _go(tester, '/');
      await _go(tester, '/tools/assets');
      expect(byKey('active-assets-submit'), findsNothing);
      await _go(tester, '/tools/assets/BTC');
      await tapOn(tester, byKey('asset-trade'));
      expect(byKey('asset-submit'), findsNothing);
      expect(tester.takeException(), isNull);
      await _closeSheet(tester, find.byType(Text).last);
      await endApp(tester, container);
    });
  }

  testWidgets('a deal: added with its own price, edited, then deleted', (tester) async {
    final container = await _bootSeeded(tester, usualPhone);
    AssetsState state() => container.read(assetsProvider);
    num count() => state().myAssets.firstWhere((a) => a['key'] == 'USD')['count'] as num;
    await _go(tester, '/tools/assets');
    await tapOn(tester, byKey('assets-header-add'));
    // nothing picked: a toast, and the form stays
    await tester.enterText(_input('asset-size'), '۱۰');
    await saveWith(tester, byKey('asset-submit'));
    expect(byKey('asset-submit'), findsOneWidget);
    expect(state().assetTransactions, hasLength(3));
    await _drainToasts(tester);

    await tapOn(tester, byKey('asset-type'));
    await tapOn(tester, find.text('همه'));
    await tapOn(tester, byKey('rates-category-currency'));
    await tapOn(tester, byKey('rate-USD'));
    expect(byKey('asset-selection'), findsNothing);
    await tapOn(tester, byKey('asset-unit-price'));
    expect(tester.widget<EditableText>(_input('input-unitPrice')).controller.text, '100,000');
    await tester.enterText(_input('input-unitPrice'), '۸۰۰۰۰');
    await tapOn(tester, byKey('unit-price-submit'));
    expect(tester.widget<Text>(byKey('asset-deal-value')).textSpan!.toPlainText(), startsWith('800,000'));
    await saveWith(tester, byKey('asset-submit'));
    expect(tester.takeException(), isNull);
    expect(byKey('asset-submit'), findsNothing);
    final added = state().assetTransactions.firstWhere((t) => t['size'] == 10);
    expect((added['priceAt'], added['type'], count()), (80000, 'buy', 110));

    // its page: newest first
    await tapOn(tester, byKey('asset-USD'));
    expect(_top(tester, 'asset-tx-${added['id']}'), lessThan(_top(tester, 'asset-tx-t2')));
    expect(_top(tester, 'asset-tx-t2'), lessThan(_top(tester, 'asset-tx-t1')));

    // edited into a sell, at the market's price
    await tapOn(tester, byKey('asset-tx-${added['id']}'));
    await tapOn(tester, find.text('فروش').last);
    await tester.enterText(_input('asset-size'), '5');
    await tapOn(tester, byKey('asset-unit-price'));
    await tapOn(tester, byKey('unit-price-market'));
    await saveWith(tester, byKey('asset-submit'));
    expect(tester.takeException(), isNull);
    final edited = state().assetTransactions.firstWhere((t) => t['id'] == added['id']);
    expect((edited['type'], edited['size'], edited['priceAt'], count()), ('sell', 5, 100000, 95));

    // more than there is: refused
    await tapOn(tester, byKey('asset-tx-${added['id']}'));
    await tester.enterText(_input('asset-size'), '500');
    await saveWith(tester, byKey('asset-submit'));
    expect(byKey('asset-submit'), findsOneWidget);
    expect(count(), 95);
    await tapOn(tester, byKey('asset-delete'));
    await saveWith(tester, find.text('حذف کن!'));
    expect(byKey('asset-submit'), findsNothing);
    expect((count(), state().assetTransactions.length), (100, 3));

    // the asset itself, back on the list
    await tapOn(tester, byKey('asset-detail-menu'));
    await tapOn(tester, byKey('asset-menu-delete'));
    await saveWith(tester, find.text('حذف کن!'));
    expect(tester.takeException(), isNull);
    expect(state().myAssets, hasLength(1));
    expect(byKey('assets-add-card'), findsOneWidget);
    await endApp(tester, container);
  });

  testWidgets('assets: the orders slide, and one is dragged', (tester) async {
    final container = await _bootSeeded(tester, usualPhone);
    await tester.runAsync(() async {
      // the dearer one last
      final store = container.read(assetsProvider.notifier);
      await store.reorderAssets(container.read(assetsProvider).sortedAssets.reversed.toList());
    });
    await _go(tester, '/tools/assets');
    expect(_top(tester, 'asset-USD'), lessThan(_top(tester, 'asset-BTC')));

    Future<void> sortBy(String mode) async {
      await tapOn(tester, byKey('options-trigger'));
      await tapOn(tester, byKey('option-sort'));
      await tapOn(tester, byKey('option-$mode'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: mode);
    }

    await sortBy('value');
    expect(_top(tester, 'asset-BTC'), lessThan(_top(tester, 'asset-USD')));
    await sortBy('custom');
    expect(_top(tester, 'asset-USD'), lessThan(_top(tester, 'asset-BTC')));

    final handle = find.descendant(of: byKey('asset-slot-a1'), matching: find.byType(ReorderableDragStartListener));
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.runAsync(() async {
      await gesture.up();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_top(tester, 'asset-BTC'), lessThan(_top(tester, 'asset-USD')));
    expect([for (final a in container.read(assetsProvider).sortedAssets) a['id']], ['a0', 'a1']);
    await endApp(tester, container);
  });

  testWidgets('rates: a search, a star, the favorites and a custom one deleted', (tester) async {
    final container = await _bootSeeded(tester, usualPhone, assets: 3);
    AssetsState state() => container.read(assetsProvider);
    await _go(tester, '/tools/currency');
    expect(byKey('favorite-USD'), findsOneWidget);
    await tapOn(tester, find.text('همه'));
    // folded until opened
    expect(byKey('rate-GOLD'), findsNothing);
    await tapOn(tester, byKey('rates-category-gold'));
    await tester.runAsync(() async {
      await tester.tap(byKey('rate-star-GOLD'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
    });
    await tester.pumpAndSettle();
    expect(state().favoriteAssetsValue, ['USD', 'BTC', 'GOLD']);

    await tester.enterText(_input('rates-search'), 's3');
    await tester.pumpAndSettle();
    expect(byKey('rate-S3'), findsOneWidget);
    expect(byKey('rate-GOLD'), findsNothing);
    await tester.enterText(_input('rates-search'), 'zzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('zzz'), findsWidgets);
    await tester.enterText(_input('rates-search'), 'custom');
    await tester.pumpAndSettle();

    await tapOn(tester, byKey('rate-options-CUSTOM-1'));
    expect(tester.takeException(), isNull);
    await tapOn(tester, find.text('حذف'));
    await saveWith(tester, find.text('حذف کن!'));
    expect(tester.takeException(), isNull);
    expect(state().assetsValue.any((a) => a['key'] == 'CUSTOM-1'), isFalse);
    expect(state().myAssets, hasLength(2));
    await endApp(tester, container);
  });

  testWidgets('no rates yet: the empty states, and a failed refresh', (tester) async {
    final container = await _bootSeeded(tester, smallPhone, assets: 0, hasRates: false);
    for (final (path, refresh) in [('/tools/assets', 'assets-refresh'), ('/tools/currency', 'rates-refresh')]) {
      await _go(tester, path);
      await tester.runAsync(() async {
        await tester.tap(byKey(refresh));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await _drainToasts(tester);
      expect(tester.takeException(), isNull, reason: path);
    }
    await tapOn(tester, find.text('همه'));
    expect(byKey('rates-empty-action'), findsOneWidget);
    await endApp(tester, container);
  });

  testWidgets('a goal can hold an asset, valued at its price', (tester) async {
    final container = await _bootSeeded(tester, usualPhone);
    container.read(userProvider.notifier).setCurrency({'name': 'تومان'});
    await tester.runAsync(() async {
      await dbPromise.putRecord('goals', {
        'id': 'g1',
        'title': 'سفر',
        'targetAmount': 10000000,
        'currency': 'تومان',
        'icon': 'wallet',
        'color': 'blue',
        'index': 0,
        'isDeleted': false,
        'lastModified': 1,
      });
      await dbPromise.putRecord('goalEntries', {
        'id': 'e1',
        'goal': 'g1',
        'type': 'set',
        'sourceType': 'asset',
        'source': 'a1',
        'amount': 20,
        'date': daysFromNow(0),
        'isDeleted': false,
        'lastModified': 1,
      });
      await container.read(goalProvider.notifier).loadGoals();
      await container.read(goalProvider.notifier).loadGoalEntries();
    });
    await tester.pumpAndSettle();
    final goal = container.read(goalProvider).goals.firstWhere((g) => g['id'] == 'g1');
    final savings = container.read(goalSavingsProvider);
    expect((savings.goalSavedAmount(goal), savings.goalProgress(goal)), (2000000, 20));
    expect(savings.goalSources(goal).single.name, 'دلار');
    expect(savings.freeAmount({'sourceType': 'asset', 'source': 'a1'}), 80);
    await endApp(tester, container);
  });
}
