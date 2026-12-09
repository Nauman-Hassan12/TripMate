import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/main.dart';
import 'package:tripmate/models/booking.dart';
import 'package:tripmate/models/expense.dart';
import 'package:tripmate/models/packing_item.dart';
import 'package:tripmate/models/participant.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/utils/trip_summary.dart';

Future<void> settleDb(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }
}

/// Pumps until [finder] shows up, letting real database work run in between.
Future<void> pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 50 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsWidgets);
}

const trip = Trip(
  id: 1,
  name: 'Hunza',
  destination: 'Karimabad',
  startDate: '2026-12-10',
  endDate: '2026-12-14',
  budget: 50000,
);

Expense expense(String category, double amount) => Expense(
  tripId: 1,
  title: category,
  amount: amount,
  category: category,
  date: '2026-12-10',
);

void main() {
  group('Trip length', () {
    test('counts the first and last day', () {
      expect(tripDays('2026-12-10', '2026-12-14'), 5);
      expect(tripDays('2026-12-10', '2026-12-10'), 1);
      expect(tripDays('2026-12-30', '2027-01-02'), 4); // across a year
      expect(tripDays('2026-03-28', '2026-03-30'), 3); // across a DST change
    });

    test('unknown when a date is missing or out of order', () {
      expect(tripDays('Not set', '2026-12-14'), isNull);
      expect(tripDays('2026-12-14', '2026-12-10'), isNull);
    });
  });

  group('TripSummary', () {
    test('totals, category shares (largest first) and per-day figures', () {
      final s = TripSummary.build(
        trip: trip,
        expenses: [
          expense('Food', 6000),
          expense('Transport', 9000),
          expense('Food', 3000),
          expense('Other', 2000),
        ],
      );
      expect(s.days, 5);
      expect(s.spent, 20000);
      expect(s.expenseCount, 4);
      expect(s.remaining, 30000);
      expect(s.overBudget, isFalse);
      expect(s.perDay, 4000);
      expect(s.budgetPerDay, 10000);
      expect(s.byCategory.map((c) => (c.category, c.amount, c.share)), [
        ('Food', 9000, 0.45),
        ('Transport', 9000, 0.45), // tie: alphabetical
        ('Other', 2000, 0.1),
      ]);
    });

    test('over budget, and nothing spent', () {
      final over = TripSummary.build(
        trip: trip,
        expenses: [expense('Food', 60000)],
      );
      expect(over.overBudget, isTrue);
      expect(over.remaining, -10000);

      final empty = TripSummary.build(trip: trip);
      expect(empty.spent, 0);
      expect(empty.byCategory, isEmpty);
      expect(empty.perDay, 0);
    });

    test('counts packing, people and bookings; first dated booking', () {
      final s = TripSummary.build(
        trip: trip,
        packing: const [
          PackingItem(tripId: 1, name: 'A', category: 'Other', packed: true),
          PackingItem(tripId: 1, name: 'B', category: 'Other'),
        ],
        people: const [
          Participant(tripId: 1, name: 'Ali'),
          Participant(tripId: 1, name: 'Sara'),
        ],
        bookings: const [
          Booking(id: 1, tripId: 1, type: 'Other', title: 'No date'),
          Booking(
            id: 2,
            tripId: 1,
            type: 'Hotel',
            title: 'Hotel',
            date: '2026-12-11',
          ),
          Booking(
            id: 3,
            tripId: 1,
            type: 'Bus',
            title: 'Bus',
            date: '2026-12-10',
          ),
        ],
      );
      expect((s.packed, s.packingTotal, s.people, s.bookings), (1, 2, 2, 3));
      expect(s.firstBooking!.title, 'Bus');
    });

    test('per-day figures are unknown when dates are not set', () {
      const old = Trip(
        name: 'Old',
        destination: 'X',
        startDate: 'Not set',
        endDate: 'Not set',
        budget: 1000,
      );
      final s = TripSummary.build(trip: old);
      expect((s.days, s.perDay, s.budgetPerDay), (null, null, null));
    });
  });

  group('Trip overview screen', () {
    late Directory dir;
    late Database db;
    late int tripId;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('tripmate_sum');
      db = await TripDatabase.openAt(join(dir.path, 's.db'));
      TripDatabase.useDatabaseForTesting(db);
      final t = TripDatabase.instance;
      tripId = await t.add(
        const Trip(
          name: 'Hunza',
          destination: 'Karimabad',
          startDate: '2026-12-10',
          endDate: '2026-12-14',
          budget: 50000,
        ),
      );
      await t.addExpense(
        Expense(
          tripId: tripId,
          title: 'Hotel',
          amount: 30000,
          category: 'Accommodation',
          date: '2026-12-10',
        ),
      );
      await t.addExpense(
        Expense(
          tripId: tripId,
          title: 'Fuel',
          amount: 25000,
          category: 'Transport',
          date: '2026-12-10',
        ),
      );
      await t.addParticipant(Participant(tripId: tripId, name: 'Ali'));
      await t.addBooking(
        Booking(
          tripId: tripId,
          type: 'Hotel',
          title: 'Eagle Nest',
          date: '2026-12-10',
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

    testWidgets('tapping a trip shows its summary and refreshes counts', (
      tester,
    ) async {
      phoneSize(tester);
      await tester.pumpWidget(const TripMate());
      await settleDb(tester);
      expect(find.textContaining('Tap a trip'), findsOneWidget);

      await tester.tap(find.text('Karimabad'));
      await pumpUntilFound(tester, find.text('Over budget by'));

      expect(find.text('10 Dec 2026 – 14 Dec 2026 · 5 days'), findsOneWidget);
      expect(find.text('Over budget by'), findsOneWidget);
      expect(find.text('PKR 5,000'), findsOneWidget);
      expect(find.text('PKR 11,000'), findsOneWidget); // 55,000 ÷ 5 days
      expect(find.text('PKR 30,000 · 55%'), findsOneWidget);
      expect(find.text('PKR 25,000 · 45%'), findsOneWidget);
      expect(tester.takeException(), isNull); // no overflow at 360dp

      // The section list is further down; scroll to it.
      await tester.scrollUntilVisible(find.text('Fuel estimator'), 300);
      expect(find.text('2 expenses · PKR 55,000'), findsOneWidget);
      expect(find.text('1 person'), findsOneWidget);
      expect(find.text('No items yet'), findsOneWidget);
      expect(
        find.text('1 booking · first: Eagle Nest, 10 Dec 2026'),
        findsOneWidget,
      );

      // Add a packing item on the packing screen, come back, count updates.
      final packingTile = find.widgetWithText(ListTile, 'Packing');
      await tester.ensureVisible(packingTile);
      await tester.pump();
      await tester.tap(packingTile);
      await pumpUntilFound(tester, find.text('Hunza packing'));
      await tester.pump(const Duration(seconds: 1)); // finish the slide-in
      await tester.runAsync(
        () => TripDatabase.instance.addPackingItem(
          PackingItem(tripId: tripId, name: 'Shawl', category: 'Clothes'),
        ),
      );
      await tester.pageBack();
      await pumpUntilFound(tester, find.text('0 of 1 packed'));
    });
  });
}
