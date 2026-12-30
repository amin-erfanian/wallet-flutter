import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/components/common/doughnut_chart.dart';

void main() {
  testWidgets('a tap on the ring picks its slice, clockwise from the top; the hole picks none', (tester) async {
    final tapped = <int>[];
    Widget chart(List<double> values) => MaterialApp(
          home: Center(
            child: SizedBox(
              width: 340,
              height: 300,
              child: DoughnutChart(
                borderColor: Colors.white,
                slices: [for (final value in values) (value: value, color: Colors.red)],
                onSliceTap: tapped.add,
              ),
            ),
          ),
        );
    await tester.pumpWidget(chart([50, 25, 25]));
    await tester.pumpAndSettle();
    final center = tester.getCenter(find.byType(DoughnutChart));
    for (final offset in const [Offset(133, 0), Offset(-95, 95), Offset(-95, -95), Offset.zero]) {
      await tester.tapAt(center + offset);
    }
    expect(tapped, [0, 1, 2]);

    // one slice is the whole ring; a tiny one still draws
    await tester.pumpWidget(chart([1]));
    await tester.pumpAndSettle();
    await tester.tapAt(center + const Offset(-133, 0));
    expect(tapped.last, 0);
    await tester.pumpWidget(chart([9999, 1, 0]));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
