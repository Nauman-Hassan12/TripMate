import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/widgets/animations.dart';

void main() {
  testWidgets('FadeSlideIn starts hidden and ends fully shown', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: FadeSlideIn(index: 3, child: Text('card')),
      ),
    );
    double opacity() => tester.widget<Opacity>(find.byType(Opacity)).opacity;
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 100)); // still in its delay
    expect(opacity(), 0);
    await tester.pumpAndSettle();
    expect(opacity(), 1);
    expect(find.text('card'), findsOneWidget);
  });

  testWidgets('AnimatedBar moves smoothly to the new value', (tester) async {
    Future<void> show(double v) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AnimatedBar(value: v)),
      ),
    );
    double value() => tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
        .value!;

    await show(0.8);
    await tester.pumpAndSettle();
    expect(value(), closeTo(0.8, 1e-9));

    await show(0.2);
    await tester.pump(const Duration(milliseconds: 200));
    expect(value(), allOf(lessThan(0.8), greaterThan(0.2))); // on its way
    await tester.pumpAndSettle();
    expect(value(), closeTo(0.2, 1e-9));

    await show(1.7); // values outside 0..1 are kept inside the bar
    await tester.pumpAndSettle();
    expect(value(), 1);
  });

  test('a trip card and its overview share the same hero tag', () {
    expect(tripHeroTag(5), tripHeroTag(5));
    expect(tripHeroTag(5), isNot(tripHeroTag(6)));
  });
}
