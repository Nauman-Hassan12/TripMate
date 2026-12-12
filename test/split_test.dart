import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/models/expense.dart';
import 'package:tripmate/models/participant.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/screens/expense_form_dialog.dart';
import 'package:tripmate/utils/trip_helpers.dart';

/// Builds a database exactly as version 4 of the app created it, with data.
Future<void> createVersion4Database(String path) async {
  final db = await openDatabase(
    path,
    version: 4,
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE trips (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'name TEXT NOT NULL, destination TEXT NOT NULL, startDate TEXT NOT NULL, '
        'endDate TEXT NOT NULL, budget REAL NOT NULL)',
      );
      await db.execute(
        'CREATE TABLE itinerary (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'tripId INTEGER NOT NULL, day TEXT NOT NULL, time TEXT NOT NULL, '
        'title TEXT NOT NULL, notes TEXT NOT NULL)',
      );
      await db.execute(
        'CREATE TABLE expenses (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'tripId INTEGER NOT NULL, title TEXT NOT NULL, amount REAL NOT NULL, '
        'category TEXT NOT NULL, date TEXT NOT NULL, notes TEXT NOT NULL)',
      );
      await db.execute(
        'CREATE TABLE participants (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'tripId INTEGER NOT NULL, name TEXT NOT NULL)',
      );
    },
  );
  await db.insert('trips', {
    'name': 'Lahore food tour',
    'destination': 'Lahore',
    'startDate': '2026-11-01',
    'endDate': '2026-11-02',
    'budget': 20000,
  });
  await db.insert('expenses', {
    'tripId': 1,
    'title': 'Nihari',
    'amount': 2400,
    'category': 'Food',
    'date': '2026-11-01',
    'notes': '',
  });
  await db.insert('participants', {'tripId': 1, 'name': 'Ali'});
  await db.close();
}

Future<List<String>> columnsOf(Database db, String table) async =>
    (await db.rawQuery('PRAGMA table_info($table)'))
        .map((r) => r['name'] as String)
        .toList();

void main() {
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() => tempDir = Directory.systemTemp.createTempSync('tripmate_split'));
  tearDown(() => tempDir.deleteSync(recursive: true));

  group('Split helpers', () {
    test('a split expense needs at least one sharer', () {
      expect(validateSplit(null, []), isNull); // not split
      expect(
        validateSplit(1, []),
        'Choose at least one person who shares this',
      );
      expect(validateSplit(1, [1, 2]), isNull);
    });

    test('equal share', () {
      expect(equalShare(3000, 3), 1000);
      expect(equalShare(1000, 3), closeTo(333.33, 0.01));
      expect(equalShare(500, 0), 0);
    });
  });

  group('Database v5 migration', () {
    test(
      'upgrading from v4 keeps data and marks old expenses unsplit',
      () async {
        final path = join(tempDir.path, 'v4.db');
        await createVersion4Database(path);

        final db = await TripDatabase.openAt(path);
        expect(await db.getVersion(), TripDatabase.schemaVersion);
        expect(await columnsOf(db, 'expenses'), contains('paidBy'));
        // v9 later adds amount and percent after these two.
        expect((await columnsOf(db, 'expense_shares')).take(2), [
          'expenseId',
          'participantId',
        ]);
        final expense = (await db.query('expenses')).single;
        expect(expense['title'], 'Nihari');
        expect(expense['amount'], 2400);
        expect(expense['paidBy'], isNull);
        expect((await db.query('participants')).single['name'], 'Ali');
        expect((await db.query('trips')).single['name'], 'Lahore food tour');
        await db.close();
      },
    );

    test('fresh install and upgraded database have the same tables', () async {
      final upgradedPath = join(tempDir.path, 'old.db');
      await createVersion4Database(upgradedPath);
      final upgraded = await TripDatabase.openAt(upgradedPath);
      final fresh = await TripDatabase.openAt(join(tempDir.path, 'new.db'));
      for (final table in [
        'trips',
        'itinerary',
        'expenses',
        'participants',
        'expense_shares',
      ]) {
        expect(
          await columnsOf(fresh, table),
          await columnsOf(upgraded, table),
          reason: table,
        );
      }
      await upgraded.close();
      await fresh.close();
    });
  });

  group('Saving split expenses', () {
    late Database db;
    final tripDb = TripDatabase.instance;
    late int tripId, ali, sara, usman;

    setUp(() async {
      db = await TripDatabase.openAt(join(tempDir.path, 's.db'));
      TripDatabase.useDatabaseForTesting(db);
      tripId = await tripDb.add(
        const Trip(
          name: 'Swat',
          destination: 'Kalam',
          startDate: '2026-12-20',
          endDate: '2026-12-23',
          budget: 60000,
        ),
      );
      ali = await tripDb.addParticipant(
        Participant(tripId: tripId, name: 'Ali'),
      );
      sara = await tripDb.addParticipant(
        Participant(tripId: tripId, name: 'Sara'),
      );
      usman = await tripDb.addParticipant(
        Participant(tripId: tripId, name: 'Usman'),
      );
    });
    tearDown(() => db.close());

    Expense hotel({int? id, int? paidBy, List<int> shared = const []}) =>
        Expense(
          id: id,
          tripId: tripId,
          title: 'Hotel',
          amount: 15000,
          category: 'Accommodation',
          date: '2026-12-20',
          paidBy: paidBy,
          sharedWith: shared,
        );

    test('payer and sharers are saved and loaded', () async {
      await tripDb.addExpense(hotel(paidBy: ali, shared: [ali, sara, usman]));
      await tripDb.addExpense(
        Expense(
          tripId: tripId,
          title: 'Snacks',
          amount: 300,
          category: 'Food',
          date: '2026-12-19',
        ),
      );

      final list = await tripDb.getExpenses(tripId);
      final h = list.firstWhere((e) => e.title == 'Hotel');
      final s = list.firstWhere((e) => e.title == 'Snacks');
      expect(h.paidBy, ali);
      expect(h.sharedWith, [ali, sara, usman]);
      expect(h.isSplit, isTrue);
      expect(s.paidBy, isNull);
      expect(s.sharedWith, isEmpty);
      expect(s.isSplit, isFalse);
    });

    test('editing replaces the sharers', () async {
      final id = await tripDb.addExpense(
        hotel(paidBy: ali, shared: [ali, sara, usman]),
      );
      await tripDb.updateExpense(hotel(id: id, paidBy: sara, shared: [sara]));
      var e = (await tripDb.getExpenses(tripId)).single;
      expect(e.paidBy, sara);
      expect(e.sharedWith, [sara]);

      await tripDb.updateExpense(hotel(id: id)); // switch to "not split"
      e = (await tripDb.getExpenses(tripId)).single;
      expect(e.paidBy, isNull);
      expect(e.sharedWith, isEmpty);
      expect(await db.query('expense_shares'), isEmpty);
    });

    test('deleting an expense removes its shares', () async {
      final id = await tripDb.addExpense(
        hotel(paidBy: ali, shared: [ali, sara]),
      );
      await tripDb.deleteExpense(id);
      expect(await db.query('expense_shares'), isEmpty);
    });

    test('deleting a trip removes its shares only', () async {
      await tripDb.addExpense(hotel(paidBy: ali, shared: [ali, sara]));
      final otherTrip = await tripDb.add(
        const Trip(
          name: 'Other',
          destination: 'Karachi',
          startDate: '2027-01-01',
          endDate: '2027-01-02',
          budget: 1,
        ),
      );
      final zara = await tripDb.addParticipant(
        Participant(tripId: otherTrip, name: 'Zara'),
      );
      await tripDb.addExpense(
        Expense(
          tripId: otherTrip,
          title: 'Taxi',
          amount: 900,
          category: 'Transport',
          date: '2027-01-01',
          paidBy: zara,
          sharedWith: [zara],
        ),
      );

      await tripDb.delete(tripId);
      final remaining = await db.query('expense_shares');
      expect(remaining, hasLength(1));
      expect(remaining.single['participantId'], zara);
    });

    test('a person used in an expense cannot be removed', () async {
      await tripDb.addExpense(hotel(paidBy: ali, shared: [sara]));
      expect(await tripDb.countExpensesUsing(ali), 1); // as payer
      expect(await tripDb.countExpensesUsing(sara), 1); // as sharer
      expect(await tripDb.countExpensesUsing(usman), 0);

      expect(() => tripDb.deleteParticipant(sara), throwsStateError);
      await tripDb.deleteParticipant(usman); // unused: allowed
      expect((await tripDb.getParticipants(tripId)).map((p) => p.name), [
        'Ali',
        'Sara',
      ]);
    });
  });

  group('Expense form split section', () {
    const people = [
      Participant(id: 1, tripId: 1, name: 'Ali'),
      Participant(id: 2, tripId: 1, name: 'Sara'),
      Participant(id: 3, tripId: 1, name: 'Usman'),
    ];

    Future<List<Object?>> open(WidgetTester tester, Widget dialog) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final results = <Object?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async => results.add(
                await showDialog<Object>(
                  context: context,
                  builder: (_) => dialog,
                ),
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

    Future<void> fillBasics(WidgetTester tester) async {
      await tester.enterText(find.byType(TextFormField).at(0), 'Dinner');
      await tester.enterText(find.byType(TextFormField).at(1), '3000');
      await tester.pump();
    }

    Future<void> choosePayer(WidgetTester tester, String name) async {
      await tester.tap(find.text('Not split'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    testWidgets('without people it shows a tip and saves unsplit', (
      tester,
    ) async {
      final results = await open(tester, const ExpenseFormDialog(tripId: 1));
      expect(find.textContaining('add people'), findsOneWidget);
      await fillBasics(tester);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final e = results.single as Expense;
      expect(e.paidBy, isNull);
      expect(e.sharedWith, isEmpty);
    });

    testWidgets('split between everyone by default, with per-person share', (
      tester,
    ) async {
      final results = await open(
        tester,
        const ExpenseFormDialog(tripId: 1, people: people),
      );
      await fillBasics(tester);
      await choosePayer(tester, 'Sara');
      expect(find.text('PKR 1,000 each'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final e = results.single as Expense;
      expect(e.paidBy, 2);
      expect(e.sharedWith, [1, 2, 3]);
    });

    testWidgets('un-ticking everyone is rejected', (tester) async {
      final results = await open(
        tester,
        const ExpenseFormDialog(tripId: 1, people: people),
      );
      await fillBasics(tester);
      await choosePayer(tester, 'Ali');
      for (final name in ['Ali', 'Sara', 'Usman']) {
        await tester.tap(find.widgetWithText(FilterChip, name));
        await tester.pump();
      }
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        find.text('Choose at least one person who shares this'),
        findsOneWidget,
      );
      expect(results, isEmpty);

      await tester.tap(find.widgetWithText(FilterChip, 'Usman'));
      await tester.pump();
      expect(find.text('PKR 3,000 each'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((results.single as Expense).sharedWith, [3]);
    });

    testWidgets('editing keeps the saved payer and sharers', (tester) async {
      final results = await open(
        tester,
        ExpenseFormDialog(
          tripId: 1,
          people: people,
          expense: Expense(
            id: 7,
            tripId: 1,
            title: 'Fuel',
            amount: 9000,
            category: 'Transport',
            date: '2026-12-20',
            paidBy: 3,
            sharedWith: [1, 3],
          ),
        ),
      );
      expect(find.text('PKR 4,500 each'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final e = results.single as Expense;
      expect(e.paidBy, 3);
      expect(e.sharedWith, [1, 3]);
    });
  });
}
