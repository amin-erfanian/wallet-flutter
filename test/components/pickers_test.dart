import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/components/common/time_picker.dart';
import 'package:poolato/components/general/calendar.dart';
import 'package:poolato/components/general/date_picker.dart';
import 'package:poolato/theme/app_theme.dart';

Widget _host(Widget child) => MaterialApp(
      theme: buildPoolatoTheme(isDark: false, palette: 'spring'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

void main() {
  testWidgets('date picker: tap a day, month/year arrows and sheets',
      (tester) async {
    String value = '1405/8/10';
    await tester.pumpWidget(_host(StatefulBuilder(
      builder: (context, setState) => DatePicker(
        value: value,
        onChanged: (v) => setState(() => value = v),
      ),
    )));
    expect(find.text('آبان'), findsOneWidget);
    expect(find.text('۱۴۰۵'), findsOneWidget);
    expect(find.text('شنبه'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('day-20')));
    await tester.pump();
    expect(value, '1405/8/20');
    expect(find.text('۲۰'), findsOneWidget);

    // month arrows wrap the year
    await tester.tap(find.bySemanticsLabel('ماه بعد'));
    await tester.pump();
    expect(find.text('آذر'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('سال قبل'));
    await tester.pump();
    expect(find.text('۱۴۰۴'), findsOneWidget);

    // month sheet
    await tester.tap(find.byKey(const ValueKey('month-label')));
    await tester.pumpAndSettle();
    expect(find.text('انتخاب ماه'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('month-0')));
    await tester.pumpAndSettle();
    expect(find.text('انتخاب ماه'), findsNothing);
    expect(find.text('فروردین'), findsOneWidget);

    // year sheet, newest first, starting 10 years after the current one
    await tester.tap(find.byKey(const ValueKey('year-label')));
    await tester.pumpAndSettle();
    expect(find.text('انتخاب سال'), findsOneWidget);
    expect(find.byKey(const ValueKey('year-1404')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('year-1404')).hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('انتخاب سال'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('day-1')));
    await tester.pump();
    expect(value, '1404/1/1');
  });

  testWidgets('date picker: a Farvardin value opens on Farvardin',
      (tester) async {
    await tester.pumpWidget(_host(const DatePicker(value: '1405/1/5')));
    expect(find.text('فروردین'), findsOneWidget);
  });

  testWidgets('calendar: no today button, due bullets render', (tester) async {
    await tester.pumpWidget(_host(const Calendar(
      value: '1405/8/10',
      dueDates: ['1405/8/12'],
    )));
    expect(find.text('برو به امروز'), findsNothing);
    expect(find.text('آبان 1405'), findsOneWidget);
  });

  testWidgets('time picker shows labels and the initial value',
      (tester) async {
    await tester.pumpWidget(_host(const TimePicker(
      value: (hour: 9, minute: 30),
      showLabels: true,
    )));
    expect(find.text('ساعت'), findsOneWidget);
    expect(find.text('دقیقه'), findsOneWidget);
    expect(find.text('9'), findsWidgets);
    expect(find.text('30'), findsWidgets);
  });
}
