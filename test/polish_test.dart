import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/main.dart';
import 'package:tripmate/models/expense.dart';
import 'package:tripmate/models/itinerary_item.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/screens/activity_form_dialog.dart';
import 'package:tripmate/screens/expense_form_dialog.dart';
import 'package:tripmate/screens/expenses_screen.dart';
import 'package:tripmate/screens/itinerary_screen.dart';
import 'package:tripmate/utils/trip_helpers.dart';

/// Opens [dialog] from a button; the returned list receives its result.
Future<List<Object?>> openDialog(WidgetTester tester, Widget dialog) async {
  final results = <Object?>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async => results.add(
            await showDialog<Object>(context: context, builder: (_) => dialog),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return results;
}

/// Lets real database work (which runs outside the test clock) finish.
Future<void> settleDb(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }
}

void main() {
  group('Money and time helpers', () {
    test('formatMoney keeps paisa only when present', () {
      expect(formatMoney(25000), '25,000');
      expect(formatMoney(850.5), '850.50');
      expect(formatMoney(1234567.25), '1,234,567.25');
      expect(amountInputText(850), '850');
      expect(amountInputText(850.5), '850.5');
    });

    test('times are stored as HH:mm and shown in 12-hour format', () {
      expect(toStorageTime(9, 5), '09:05');
      expect(timeToMinutes('09:05'), 545);
      expect(timeToMinutes('25:00'), isNull);
      expect(timeToMinutes('10:30 AM'), isNull);
      expect(formatActivityTime('14:05'), '2:05 PM');
      expect(formatActivityTime(''), '');
      expect(formatActivityTime('after lunch'), 'after lunch');
    });

    test('activities sort by time of day, untimed first', () {
      final times = ['14:00', 'evening', '09:30', '', '10:00'];
      times.sort(compareActivityTimes);
      expect(times, ['', '09:30', '10:00', '14:00', 'evening']);
    });
  });

  group('ExpenseFormDialog', () {
    testWidgets('validates and returns a new expense', (tester) async {
      final results = await openDialog(
        tester,
        const ExpenseFormDialog(tripId: 3),
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a title'), findsOneWidget);
      expect(find.text('Enter an amount'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), ' Lunch ');
      await tester.enterText(find.byType(TextFormField).at(1), '1,250.5');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final saved = results.single as Expense;
      expect(saved.tripId, 3);
      expect(saved.title, 'Lunch');
      expect(saved.amount, 1250.5);
      expect(saved.category, 'Food');
    });

    testWidgets('an unknown older category does not crash', (tester) async {
      final results = await openDialog(
        tester,
        ExpenseFormDialog(
          tripId: 1,
          expense: Expense(
            id: 9,
            tripId: 1,
            title: 'Gift',
            amount: 500,
            category: 'Gifts',
            date: 'bad date',
          ),
        ),
      );
      expect(find.text('Gifts'), findsOneWidget);
      expect(find.text('500'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((results.single as Expense).category, 'Gifts');
    });
  });

  group('ActivityFormDialog', () {
    const trip = Trip(
      id: 1,
      name: 'Murree',
      destination: 'Murree',
      startDate: '2026-12-10',
      endDate: '2026-12-12',
      budget: 0,
    );

    testWidgets('requires a title; date preset; times optional', (
      tester,
    ) async {
      final results = await openDialog(
        tester,
        ActivityFormDialog(trip: trip, initialDate: DateTime(2026, 12, 11)),
      );
      expect(find.text('Friday, 11 December · Day 2'), findsOneWidget);
      expect(find.text('No time set'), findsNWidgets(2)); // start and end

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter an activity'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), 'Mall Road');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final saved = results.single as ItineraryItem;
      expect(saved.date, '2026-12-11');
      expect(saved.day, 'Day 2');
      expect(saved.time, '');
      expect(saved.title, 'Mall Road');
    });

    testWidgets('older free-text time is kept and can be cleared', (
      tester,
    ) async {
      final results = await openDialog(
        tester,
        ActivityFormDialog(
          trip: trip,
          item: ItineraryItem(
            id: 4,
            tripId: 1,
            day: 'Day 1',
            date: '2026-12-10',
            time: 'after lunch',
            title: 'Museum',
            notes: '',
          ),
        ),
      );
      expect(find.text('after lunch'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear time'));
      await tester.pump();
      expect(find.text('No time set'), findsNWidgets(2));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((results.single as ItineraryItem).time, '');
    });
  });

  group('Screens with a real database', () {
    late Directory dir;
    late Database db;
    late int tripId;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('tripmate_ui');
      db = await TripDatabase.openAt(join(dir.path, 'ui.db'));
      TripDatabase.useDatabaseForTesting(db);
      tripId = await TripDatabase.instance.add(
        const Trip(
          name: 'Northern Areas Adventure',
          destination: 'Hunza and Skardu',
          startDate: '2026-12-10',
          endDate: '2026-12-15',
          budget: 0,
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

    testWidgets('home trip card fits a 360dp phone', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(const TripMate());
      await settleDb(tester);

      expect(find.text('Northern Areas Adventure'), findsOneWidget);
      expect(find.text('Itinerary'), findsOneWidget);
      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text('Packing'), findsOneWidget);
      expect(tester.takeException(), isNull); // no overflow errors
    });

    testWidgets('itinerary groups by date and sorts times', (tester) async {
      await tester.runAsync(() async {
        for (final (date, time, title) in [
          ('2026-12-11', '14:00', 'Lunch'),
          ('', '', 'Fly home'), // an old "Day 10" that had no date
          ('2026-12-11', '09:30', 'Breakfast'),
          ('2026-12-10', '', 'Arrive'),
        ]) {
          await TripDatabase.instance.addItem(
            ItineraryItem(
              tripId: tripId,
              day: date.isEmpty ? 'Day 10' : '',
              date: date,
              time: time,
              title: title,
              notes: '',
            ),
          );
        }
      });
      final trip = (await tester.runAsync(
        () => TripDatabase.instance.getTrips(),
      ))!.single;
      await tester.pumpWidget(MaterialApp(home: ItineraryScreen(trip: trip)));
      await settleDb(tester);

      final order = [
        'Thursday, 10 December – Day 1',
        'Arrive',
        'Friday, 11 December – Day 2',
        'Breakfast',
        'Lunch',
        'Saturday, 12 December – Day 3',
      ].map((t) => tester.getTopLeft(find.text(t)).dy).toList();
      expect(order, [...order]..sort());
      expect(find.text('9:30 AM · Day 2'), findsOneWidget);
      // Old undated activity is kept in its own group, at the end.
      await tester.scrollUntilVisible(
        find.text('Fly home'),
        200,
        scrollable: find.byType(Scrollable).last, // the list, not the strip
      );
      expect(find.text('Not scheduled'), findsOneWidget);
      expect(find.textContaining('Was "Day 10"'), findsOneWidget);
    });

    testWidgets('zero budget with spending shows over budget', (tester) async {
      phoneSize(tester);
      await tester.runAsync(
        () => TripDatabase.instance.addExpense(
          Expense(
            tripId: tripId,
            title: 'Jeep hire',
            amount: 12000.5,
            category: 'Transport',
            date: '2026-12-11',
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ExpensesScreen(
            tripId: tripId,
            tripName: 'Northern Areas Adventure',
            tripBudget: 0,
          ),
        ),
      );
      await settleDb(tester);

      expect(find.text('Over budget by'), findsOneWidget);
      expect(find.text('PKR 12,000.50'), findsNWidgets(3));
      expect(find.text('You are over your trip budget.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
