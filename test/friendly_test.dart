import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/main.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/utils/trip_helpers.dart';
import 'package:tripmate/utils/trip_summary.dart';

Trip trip(int id, String start, String end) => Trip(
  id: id,
  name: 'Trip $id',
  destination: 'Place $id',
  startDate: start,
  endDate: end,
  budget: 1000,
);

void main() {
  final today = DateTime(2026, 12, 10, 18, 30); // evening: time is ignored

  group('Trip status', () {
    String? label(String s, String e) =>
        tripStatus(trip(1, s, e), today)?.label;

    test('upcoming, ongoing and finished', () {
      expect(label('2026-12-22', '2026-12-26'), 'In 12 days');
      expect(label('2026-12-11', '2026-12-12'), 'Starts tomorrow');
      expect(label('2026-12-10', '2026-12-12'), 'Starts today');
      expect(label('2026-12-09', '2026-12-12'), 'Day 2 of 4');
      expect(label('2026-12-05', '2026-12-10'), 'Day 6 of 6'); // last day
      expect(label('2026-12-01', '2026-12-09'), 'Finished');
    });

    test('no status without proper dates', () {
      expect(label('Not set', '2026-12-12'), isNull);
      expect(label('2026-12-12', '2026-12-01'), isNull);
    });
  });

  test('home order: now, then soonest upcoming, then latest finished', () {
    final list = [
      trip(1, '2026-11-01', '2026-11-05'), // finished long ago
      trip(2, '2027-01-10', '2027-01-12'), // upcoming, later
      trip(3, 'Not set', 'Not set'), // no dates
      trip(4, '2026-12-08', '2026-12-12'), // happening now
      trip(5, '2026-12-01', '2026-12-04'), // finished recently
      trip(6, '2026-12-20', '2026-12-22'), // upcoming, sooner
      trip(7, 'Not set', 'Not set'), // no dates, newer
    ]..sort((a, b) => compareTripsForHome(a, b, today));
    expect(list.map((t) => t.id), [4, 6, 2, 5, 1, 7, 3]);
  });

  group('Home screen', () {
    late Directory dir;
    late Database db;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('tripmate_friendly');
      db = await TripDatabase.openAt(join(dir.path, 'f.db'));
      TripDatabase.useDatabaseForTesting(db);
    });

    tearDown(() async {
      await db.close();
      dir.deleteSync(recursive: true);
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    String day(int offset) =>
        toStorageDate(DateTime.now().add(Duration(days: offset)));

    testWidgets('empty home invites you to create a trip', (tester) async {
      await tester.pumpWidget(const TripMate());
      await settle(tester);
      expect(find.text('No trips yet'), findsOneWidget);
      await tester.tap(find.text('Create your first trip'));
      await tester.pumpAndSettle();
      expect(find.text('New trip'), findsWidgets); // the trip form opened
      expect(find.text('Trip name'), findsOneWidget);
    });

    testWidgets('cards show status and length; current trip comes first', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await TripDatabase.instance.add(
          Trip(
            name: 'Later trip',
            destination: 'Skardu',
            startDate: day(30),
            endDate: day(32),
            budget: 1000,
          ),
        );
        await TripDatabase.instance.add(
          Trip(
            name: 'Current trip',
            destination: 'Lahore',
            startDate: day(-1),
            endDate: day(1),
            budget: 1000,
          ),
        );
      });
      tester.view.physicalSize = const Size(360, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const TripMate());
      await settle(tester);

      expect(find.text('Day 2 of 3'), findsOneWidget);
      expect(find.text('In 30 days'), findsOneWidget);
      expect(find.textContaining('· 3 days'), findsNWidgets(2));
      expect(find.text('Now: Current trip · Day 2 of 3'), findsOneWidget);
      final current = tester.getTopLeft(find.text('Current trip')).dy;
      final later = tester.getTopLeft(find.text('Later trip')).dy;
      expect(current, lessThan(later));
    });

    testWidgets('home and overview fit a phone held sideways', (tester) async {
      await tester.runAsync(
        () => TripDatabase.instance.add(
          Trip(
            name: 'A trip with quite a long name for a sideways phone',
            destination: 'Hunza and Skardu',
            startDate: day(5),
            endDate: day(9),
            budget: 80000,
          ),
        ),
      );
      tester.view.physicalSize = const Size(800, 360);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const TripMate());
      await settle(tester);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Hunza and Skardu'));
      await tester.pump();
      await tester.tap(find.text('Hunza and Skardu'));
      await settle(tester);
      await settle(tester);
      expect(find.text('In 5 days'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
