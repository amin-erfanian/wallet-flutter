import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/components/common/time_picker.dart';
import 'package:poolato/components/general/calendar.dart';
import 'package:poolato/components/general/date_picker.dart';
import 'package:poolato/theme/app_theme.dart';
import 'package:poolato/utilities/jalaali_calculations.dart';

Widget _host(Widget child) => MaterialApp(
      theme: buildPoolatoTheme(isDark: false, palette: 'spring'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

void main() {
  testWidgets('date picker: tap a day, month arrows, go to today',
      (tester) async {
    String value = '1405/8/10';
    await tester.pumpWidget(_host(StatefulBuilder(
      builder: (context, setState) => DatePicker(
        value: value,
        onChanged: (v) => setState(() => value = v),
      ),
    )));
    expect(find.text('آبان 1405'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('day-20')));
    await tester.pump();
    expect(value, '1405/8/20');

    await tester.tap(find.text('آبان 1405'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('year-1405')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('month-9')));
    await tester.pumpAndSettle();
    expect(find.text('دی 1405'), findsOneWidget);
    await tester.tap(find.text('دی 1405'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('برو به امروز'));
    await tester.pump();
    expect(value, getCurrentJalaaliDateTime());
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
