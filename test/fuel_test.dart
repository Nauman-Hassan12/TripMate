import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/main.dart';
import 'package:tripmate/models/participant.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/screens/fuel_screen.dart';
import 'package:tripmate/utils/fuel.dart';

Future<void> settleDb(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }
}

Finder field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  group('Fuel maths', () {
    test('one way: litres = km ÷ km/l, cost = litres × price', () {
      final e = estimateFuel(
        distanceKm: 300,
        kmPerLitre: 12,
        pricePerLitre: 265,
      );
      expect(e.distanceKm, 300);
      expect(e.litres, 25);
      expect(e.cost, 6625);
    });

    test('round trip doubles the distance and cost', () {
      final e = estimateFuel(
        distanceKm: 300,
        kmPerLitre: 12,
        pricePerLitre: 265,
        roundTrip: true,
      );
      expect((e.distanceKm, e.litres, e.cost), (600, 50, 13250));
      expect(e.perPerson(4), 3312.5);
      expect(e.perPerson(0), 13250); // never divides by zero
    });

    test('validation', () {
      expect(validatePositive('', 'the distance'), 'Enter the distance');
      expect(validatePositive('abc', 'x'), 'Enter a valid number');
      expect(validatePositive('0', 'x'), 'Must be greater than 0');
      expect(validatePositive('-5', 'x'), 'Must be greater than 0');
      expect(validatePositive('1,200', 'x'), isNull);
      expect(validatePeopleCount('2.5'), 'Enter a whole number');
      expect(validatePeopleCount('0'), 'At least 1 person');
      expect(validatePeopleCount(' 3 '), isNull);
    });
  });

  group('Fuel screen', () {
    late Directory dir;
    late Database db;
    late int tripId;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('tripmate_fuel');
      db = await TripDatabase.openAt(join(dir.path, 'f.db'));
      TripDatabase.useDatabaseForTesting(db);
      tripId = await TripDatabase.instance.add(
        const Trip(
          name: 'Islamabad to Naran',
          destination: 'Naran',
          startDate: '2026-12-10',
          endDate: '2026-12-13',
          budget: 60000,
        ),
      );
    });

    tearDown(() async {
      await db.close();
      dir.deleteSync(recursive: true);
    });

    void phoneSize(WidgetTester tester) {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Future<Trip> savedTrip(WidgetTester tester) async =>
        (await tester.runAsync(() => TripDatabase.instance.getTrips()))!.single;

    testWidgets('calculates, splits per person and saves an expense', (
      tester,
    ) async {
      phoneSize(tester);
      await tester.runAsync(() async {
        for (final name in ['Ali', 'Sara', 'Usman']) {
          await TripDatabase.instance.addParticipant(
            Participant(tripId: tripId, name: name),
          );
        }
      });
      final trip = await savedTrip(tester);
      await tester.pumpWidget(MaterialApp(home: FuelScreen(trip: trip)));
      await settleDb(tester);

      // People sharing starts at the trip's 3 people.
      expect(
        tester
            .widget<TextFormField>(field('People sharing the cost'))
            .controller!
            .text,
        '3',
      );
      expect(
        find.textContaining('Enter the distance, mileage'),
        findsOneWidget,
      );

      await tester.enterText(field('Distance one way'), '300');
      await tester.enterText(field('Fuel price'), '265');
      await tester.pump();
      // Round trip is on by default and mileage defaults to 12 km/l.
      expect(find.text('600 km'), findsOneWidget);
      expect(find.text('50.0 litres'), findsOneWidget);
      expect(find.text('PKR 13,250'), findsOneWidget);
      expect(find.text('PKR 4,417'), findsOneWidget); // 13,250 ÷ 3, rounded
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Round trip (there and back)'));
      await tester.pump();
      expect(find.text('PKR 6,625'), findsOneWidget);

      await tester.ensureVisible(find.text('Save as expense'));
      await tester.tap(find.text('Save as expense'));
      await settleDb(tester);
      expect(find.text('Added PKR 6,625 to expenses'), findsOneWidget);

      final expenses = (await tester.runAsync(
        () => TripDatabase.instance.getExpenses(tripId),
      ))!;
      final e = expenses.single;
      expect(
        (e.title, e.amount, e.category, e.date),
        (
          'Fuel (estimate)',
          6625.0,
          'Transport',
          '2026-12-10', // the trip's start date
        ),
      );
      expect(e.notes, '300 km at 12 km/l, PKR 265/litre');
      expect(e.isSplit, isFalse);
    });

    testWidgets('invalid input shows errors and no result', (tester) async {
      final trip = await savedTrip(tester);
      await tester.pumpWidget(MaterialApp(home: FuelScreen(trip: trip)));
      await settleDb(tester);
      await tester.enterText(field('Distance one way'), '0');
      await tester.enterText(field('Fuel price'), 'abc');
      await tester.pump();
      expect(find.text('Must be greater than 0'), findsOneWidget);
      expect(find.text('Enter a valid number'), findsOneWidget);
      expect(find.text('Save as expense'), findsNothing);
    });

    testWidgets('trip menu opens the fuel estimator', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(const TripMate());
      await settleDb(tester);
      await tester.tap(find.byTooltip('Trip options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fuel estimator'));
      await settleDb(tester);
      await tester.pumpAndSettle();
      expect(find.text('Driving to Naran'), findsOneWidget);
    });
  });
}
