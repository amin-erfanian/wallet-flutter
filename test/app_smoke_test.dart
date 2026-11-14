import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/app.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:go_router/go_router.dart';
import 'package:poolato/components/common/base/base_toggle.dart';
import 'package:poolato/modules/event_bus/event_bus.dart';
import 'package:poolato/stores/user/user_notifier.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/views/lock_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _boot(WidgetTester tester, Map<String, Object> prefs) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async => null,
  );
  SharedPreferences.setMockInitialValues(prefs);
  LocalStorage.resetForTesting();
  await LocalStorage.init();
  setDatabaseForTesting(PoolatoDatabase(NativeDatabase.memory()));
  final container = ProviderContainer();
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: PoolatoApp(container: container)));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('guard sends a first-time user to the intro', (tester) async {
    await _boot(tester, {});
    expect(find.text('به نرم افزار پولاتو خوش اومدی'), findsOneWidget);

    // next -> theme step; skip -> intro finished, guard lets /signup through
    await tester.tap(find.text('بعدی'));
    await tester.pumpAndSettle();
    expect(find.text('انتخاب زمینه'), findsOneWidget);
    await tester.tap(find.text('رد کردن'));
    await tester.pumpAndSettle();
    expect(find.text('ثبت نام'), findsOneWidget);
  });

  testWidgets('passcode lock: wrong code errors, right code unlocks', (tester) async {
    await _boot(tester, {
      'user': jsonEncode({'hasSeenIntro': true, 'passcode': hashPasscode('1234')}),
    });
    expect(find.text('رمز رو وارد کن'), findsOneWidget);

    Future<void> enter(String code) async {
      for (final d in code.split('')) {
        await tester.tap(find.text(d));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    }

    await enter('1111');
    expect(find.text('رمز وارد شده اشتباهه! لطفا دوباره امتحان کن.'), findsOneWidget);
    await enter('1234');
    expect(find.text('ابزار'), findsOneWidget); // main shell footer
  });

  testWidgets('after the intro, the dashboard shell with the footer shows', (tester) async {
    await _boot(tester, {
      'user': jsonEncode({'hasSeenIntro': true}),
    });
    expect(find.text('داشبورد'), findsWidgets);
    expect(find.text('ابزار'), findsOneWidget);
  });

  testWidgets('set a passcode from /tools/passcode (choose + confirm)', (tester) async {
    final container = await _boot(tester, {'user': jsonEncode({'hasSeenIntro': true})});
    GoRouter.of(tester.element(find.text('ابزار'))).go('/tools/passcode');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BaseToggle));
    await tester.pumpAndSettle();

    Future<void> enter(String code) async {
      for (final d in code.split('')) {
        await tester.tap(find.text(d).last);
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    }

    await enter('2580');
    await enter('2580');
    expect(container.read(userProvider).passcode, hashPasscode('2580'));
    expect(find.text('تغییر رمز عبور'), findsOneWidget);
  });

  testWidgets('PREMIUM_PURCHASE opens the paywall sheet with its message', (tester) async {
    await _boot(tester, {'user': jsonEncode({'hasSeenIntro': true})});
    eventBus.publish(AppEvents.premiumPurchase, 'loan');
    await tester.pumpAndSettle();
    expect(find.text('پولاتو پلاس'), findsOneWidget);
    expect(find.textContaining('بی‌نهایت تسهیلات'), findsOneWidget);
    // guest: login prompt instead of the buy button
    expect(find.text('ورود به حساب کاربری'), findsOneWidget);
    // let the offline toast's auto-close timer finish
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}
