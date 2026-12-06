import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tezrider_portal/widgets/portal_charts.dart';

void main() {
  Widget donutAt(double width) => MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: const MultiSegmentDonutChart(
                centerValue: '92',
                centerLabel: 'Total Orders',
                segments: [
                  DonutSegment('Delivered', 38, Colors.green),
                  DonutSegment('Live / Active', 47, Colors.blue),
                  DonutSegment('Cancelled', 7, Colors.red),
                ],
              ),
            ),
          ),
        ),
      );

  for (final w in [220.0, 260.0, 340.0, 600.0]) {
    testWidgets('donut chart does not overflow at ${w.toInt()}px', (tester) async {
      await tester.pumpWidget(donutAt(w));
      expect(tester.takeException(), isNull);
      expect(find.text('Live / Active'), findsOneWidget);
    });
  }
}
