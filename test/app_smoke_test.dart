import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart' show ValueKey;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/app.dart';
import 'package:poolato/index_db/database_provider.dart';
import 'package:poolato/index_db/index_db.dart';
import 'package:go_router/go_router.dart';
import 'package:poolato/components/common/base/base_toggle.dart';
import 'package:poolato/constants/jalaali_data.dart';
import 'package:poolato/modules/event_bus/event_bus.dart';
import 'package:poolato/stores/user/user_notifier.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/utilities/jalaali_calculations.dart';
import 'package:poolato/views/lock_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool _fontsLoaded = false;

/// The main layout's update check (/app-info) fails offline and shows a toast;
/// let its auto-close timer finish before the test ends.
Future<void> _drainToasts(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

/// A token the app accepts: only its payload (_id, phone) is read.
String _fakeJwt() {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'_id': 'u1', 'phone': '09120000000'})))
      .replaceAll('=', '');
  return 'x.$payload.y';
}

Future<ProviderContainer> _boot(WidgetTester tester, Map<String, Object> prefs,
    {Map<String, String> secure = const {}}) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async => call.method == 'read' ? secure[(call.arguments as Map)['key']] : null,
  );
  // Real IranYekan metrics (the default test font draws every glyph as a
  // 1em square, which overflows fixed-height boxes like the 190px tool tiles).
  if (!_fontsLoaded) {
    final loader = FontLoader('IranYekan')
      ..addFont(rootBundle.load('assets/fonts/iran-yekan-regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/iran-yekan-bold.ttf'))
      ..addFont(rootBundle.load('assets/fonts/iran-yekan-black.ttf'));
    await loader.load();
    _fontsLoaded = true;
  }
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
    expect(find.byKey(const ValueKey('footer-tools')), findsOneWidget); // main shell footer
    await _drainToasts(tester);
  });

  testWidgets('after the intro, the dashboard shell with the footer shows', (tester) async {
    await _boot(tester, {
      'user': jsonEncode({'hasSeenIntro': true}),
    });
    expect(find.byKey(const ValueKey('footer-dashboard')), findsOneWidget);
    expect(find.byKey(const ValueKey('footer-tools')), findsOneWidget);
    await _drainToasts(tester);
  });

  testWidgets('set a passcode from /tools/passcode (choose + confirm)', (tester) async {
    final container = await _boot(tester, {'user': jsonEncode({'hasSeenIntro': true})});
    GoRouter.of(tester.element(find.byKey(const ValueKey('footer-tools')))).go('/tools/passcode');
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
    expect(find.text('تایید رمز عبور'), findsNothing); // the sheet closed
  });

  testWidgets('tools → account → edit profile: name, gender, birthdate, saved to the store', (tester) async {
    // the Plus card's star loops; reduced motion stops it (and pumpAndSettle can settle)
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final container = await _boot(tester, {'user': jsonEncode({'hasSeenIntro': true})});
    GoRouter.of(tester.element(find.byKey(const ValueKey('footer-tools')))).go('/tools');
    await tester.pumpAndSettle();
    // settings / categories / passcode open from the settings page now
    expect(find.text('دریافت اکانت ویژه'), findsOneWidget);
    expect(find.byKey(const ValueKey('tools-tile-settings')), findsNothing);
    expect(find.byKey(const ValueKey('tools-tile-loan')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tools-header-profile')));
    await tester.pumpAndSettle();
    expect(find.text('حساب کاربری'), findsOneWidget);
    expect(find.text('نام'), findsOneWidget); // the default profile's first name
    expect(find.text('وارد حساب کاربری نشده‌اید'), findsOneWidget);
    expect(find.text('ورود / ثبت نام'), findsOneWidget);
    expect(find.text('خروج از حساب کاربری'), findsNothing);
    expect(find.text('تغییر رمز عبور'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('account-profile')));
    await tester.pumpAndSettle();
    expect(find.text('ویرایش پروفایل'), findsOneWidget);
    // defaults: no gender picked (بیخیال), birthdate '' (انتخاب نشده)
    expect(find.text('انتخاب نشده'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('edit-profile-first-name')), 'علی');
    await tester.enterText(find.byKey(const ValueKey('edit-profile-last-name')), 'رضایی');
    await tester.pump();
    expect(find.text('عر'), findsOneWidget); // the avatar's initials
    await tester.tap(find.byKey(const ValueKey('edit-profile-gender-female')));
    await tester.pumpAndSettle();

    // birthdate: the sheet opens on today's month; picking a day closes it
    await tester.tap(find.byKey(const ValueKey('edit-profile-birthdate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('day-1')));
    await tester.pumpAndSettle();
    final today = getCurrentJalaaliDateTime().split('/');
    expect(find.text('1 ${JALAALI_MONTH_NAMES[int.parse(today[1]) - 1]} ${today[0]}'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('edit-profile-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('edit-profile-save')));
    await tester.pumpAndSettle();
    final profile = container.read(userProvider).profile;
    expect(profile['firstName'], 'علی');
    expect(profile['lastName'], 'رضایی');
    expect(profile['gender'], 'female');
    expect(profile['birthdate'], '${today[0]}/${today[1]}/1');
    // back on the account page
    expect(find.text('علی رضایی'), findsOneWidget);
    await _drainToasts(tester);
  });

  testWidgets('turning the passcode off asks for the current one first', (tester) async {
    final container = await _boot(tester, {
      'user': jsonEncode({'hasSeenIntro': true, 'passcode': hashPasscode('1234')}),
    });
    Future<void> enter(String code) async {
      for (final d in code.split('')) {
        await tester.tap(find.text(d).last);
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    }

    await enter('1234'); // unlock
    GoRouter.of(tester.element(find.byKey(const ValueKey('footer-tools')))).go('/tools/passcode');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BaseToggle).first);
    await tester.pumpAndSettle();
    expect(find.text('رمز فعلی رو وارد کن'), findsOneWidget);

    await enter('1111'); // wrong: still set
    expect(find.text('رمز وارد شده اشتباهه! لطفا دوباره امتحان کن.'), findsOneWidget);
    expect(container.read(userProvider).passcode, hashPasscode('1234'));

    await enter('1234');
    expect(container.read(userProvider).passcode, isNull);
    expect(container.read(userProvider).biometricEnabled, isFalse);
    expect(find.text('رمز فعلی رو وارد کن'), findsNothing);
    await _drainToasts(tester);
  });

  testWidgets('after login the initial sync overlay runs; offline it offers to continue', (tester) async {
    final container = await _boot(
      tester,
      {
        'user': jsonEncode({'hasSeenIntro': true, 'isLoggedIn': true, 'pendingInitialSync': true}),
      },
      secure: {'token': _fakeJwt()},
    );
    expect(find.text('در حال دریافت اطلاعات شما'), findsOneWidget);
    // every request fails in tests, so the sync fails
    expect(find.text('تلاش دوباره'), findsOneWidget);
    await tester.tap(find.text('ادامه بدون دریافت اطلاعات'));
    await tester.pumpAndSettle();
    expect(find.text('در حال دریافت اطلاعات شما'), findsNothing);
    expect(container.read(userProvider).pendingInitialSync, isFalse);
    expect(container.read(userProvider).isLoggedIn, isTrue);
    await _drainToasts(tester);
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
