import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/widgets/landscape_scene.dart';
import 'package:tripmate/widgets/trip_scene.dart';

const trip = Trip(
  id: 3,
  name: 'Hunza',
  destination: 'Karimabad',
  startDate: '2026-12-10',
  endDate: '2026-12-14',
  budget: 50000,
);

void main() {
  test('stableSeed gives the same number every run', () {
    expect(stableSeed('Hunza'), stableSeed('Hunza'));
    expect(stableSeed('Hunza'), isNot(stableSeed('Skardu')));
    // A fixed value: if this changed, every trip would get a new picture.
    expect(stableSeed('abc'), 7 * 31 * 31 * 31 + 97 * 31 * 31 + 98 * 31 + 99);
    expect(stableSeed('x' * 500), greaterThanOrEqualTo(0));
  });

  test('a trip keeps its scene; another trip gets a different one', () {
    expect(TripScene.seedFor(trip), TripScene.seedFor(trip));
    const other = Trip(
      id: 4,
      name: 'Hunza',
      destination: 'Karimabad',
      startDate: '2026-12-10',
      endDate: '2026-12-14',
      budget: 50000,
    );
    expect(TripScene.seedFor(other), isNot(TripScene.seedFor(trip)));
  });

  testWidgets('scenes paint at any size, including tiny ones', (tester) async {
    for (final size in [
      const Size(0, 0),
      const Size(1, 1),
      const Size(360, 120),
      const Size(800, 200),
    ]) {
      for (var p = 0; p < scenePalettes.length; p++) {
        await tester.pumpWidget(
          Center(
            child: SizedBox.fromSize(
              size: size,
              child: LandscapeScene(seed: 42, palette: p),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('the sun-rise animation runs once and finishes', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: TripScene(trip: trip, animate: true),
      ),
    );
    await tester.pumpAndSettle(); // would time out if it never stopped
    expect(tester.takeException(), isNull);
  });
}
