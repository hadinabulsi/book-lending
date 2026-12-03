import 'package:book_lending/core/bidi.dart';
import 'package:book_lending/core/charts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('startsRtl follows the first strong letter', () {
    expect(startsRtl('The Great Gatsby'), isFalse);
    expect(startsRtl('«الأمير» The Prince'), isTrue);
    expect(startsRtl('(Dune) دون'), isFalse);
    expect(startsRtl('Война и мир'), isFalse);
    expect(startsRtl('مرحبا'), isTrue);
  });

  testWidgets('donut and bar charts render with data and with zeros', (
    tester,
  ) async {
    const data = [
      ChartEntry('A', 3, Colors.brown),
      ChartEntry('B', 1, Colors.teal),
    ];
    const zeros = [ChartEntry('A', 0, Colors.brown)];
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              DonutChart(data, centerLabel: 'orders'),
              DonutChart(zeros, centerLabel: 'orders'),
              BarChart(data),
              BarChart(zeros),
            ],
          ),
        ),
      ),
    );
    expect(find.text('4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
