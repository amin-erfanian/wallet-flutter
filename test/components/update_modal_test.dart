import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/components/common/base/base_modal.dart';
import 'package:poolato/components/general/update_modal.dart';
import 'package:poolato/modules/storage_manager/local_storage.dart';
import 'package:poolato/stores/application/application_notifier.dart';
import 'package:poolato/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _open(WidgetTester tester, UpdateInfo info) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async => null,
  );
  SharedPreferences.setMockInitialValues({});
  LocalStorage.resetForTesting();
  await LocalStorage.init();
  await tester.pumpWidget(MaterialApp(
    theme: buildPoolatoTheme(isDark: false, palette: 'spring'),
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () => showBaseModal<void>(
          context,
          persistent: info.isCritical,
          builder: (_) => UpdateModalContent(updateInfo: info),
        ),
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('normal update: "متوجه شدم" stores dismissed-version',
      (tester) async {
    await _open(
      tester,
      const UpdateInfo(
          hasUpdate: true,
          isCritical: false,
          currentVersion: '1.22.1',
          releaseVersion: '1.23.0'),
    );
    expect(find.text('نسخه جدید پولاتو منتشر شده!'), findsOneWidget);
    await tester.tap(find.text('متوجه شدم'));
    await tester.pumpAndSettle();
    expect(find.text('نسخه جدید پولاتو منتشر شده!'), findsNothing);
    expect(localStorage.getItem('dismissed-version'), '1.22.1-1.23.0');
  });

  testWidgets('critical update: persistent, button disabled', (tester) async {
    await _open(
      tester,
      const UpdateInfo(
          hasUpdate: true,
          isCritical: true,
          currentVersion: '1.22.1',
          releaseVersion: '2.0.0'),
    );
    await tester.tap(find.text('به‌روزرسانی الزامی است'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5)); // barrier
    await tester.pumpAndSettle();
    expect(find.text('نسخه جدید پولاتو منتشر شده!'), findsOneWidget);
    expect(localStorage.getItem('dismissed-version'), isNull);
  });
}
