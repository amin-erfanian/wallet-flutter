import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/components/general/otp_resend.dart';
import 'package:poolato/theme/app_theme.dart';
import 'package:toastification/toastification.dart';

Widget _host(Widget child) => ToastificationWrapper(
      child: MaterialApp(
        theme: buildPoolatoTheme(isDark: false, palette: 'spring'),
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child)),
      ),
    );

void main() {
  testWidgets('counts down 60s, then resends and restarts the timer', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_host(OtpResend(resend: () async {
      calls++;
      return null;
    })));
    expect(find.text('ارسال مجدد کد تا 1:00'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('ارسال مجدد کد تا 0:59'), findsOneWidget);

    await tester.pump(const Duration(seconds: 59));
    expect(find.text('ارسال مجدد'), findsOneWidget);
    await tester.tap(find.text('ارسال مجدد'));
    await tester.pump();
    expect(calls, 1);
    expect(find.text('ارسال مجدد کد تا 1:00'), findsOneWidget);

    // let the success toast close
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('resend returning false skips the toast and the timer', (tester) async {
    await tester.pumpWidget(_host(OtpResend(delaySeconds: 1, resend: () async => false)));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('ارسال مجدد'));
    await tester.pump();
    expect(find.text('ارسال مجدد'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
