import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/models/participant.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/screens/participants_screen.dart';

/// Builds a database exactly as version 3 of the app created it.
Future<void> createVersion3Database(String path) async {
  final db = await openDatabase(
    path,
    version: 3,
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
    },
  );
  await db.insert('trips', {
    'name': 'Old trip',
    'destination': 'Hunza',
    'startDate': '2026-06-01',
    'endDate': '2026-06-05',
    'budget': 80000,
  });
  await db.insert('itinerary', {
    'tripId': 1,
    'day': 'Day 1',
    'time': '',
    'title': 'Drive',
    'notes': '',
  });
  await db.insert('expenses', {
    'tripId': 1,
    'title': 'Fuel',
    'amount': 9000,
    'category': 'Transport',
    'date': '2026-06-01',
    'notes': '',
  });
  await db.close();
}

Future<List<String>> tableNames(Database db) async => (await db.query(
  'sqlite_master',
  where: "type = 'table'",
)).map((r) => r['name'] as String).toList();

void main() {
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() => tempDir = Directory.systemTemp.createTempSync('tripmate_test'));
  tearDown(() => tempDir.deleteSync(recursive: true));

  group('Database v4 migration', () {
    test('upgrading from v3 adds participants and keeps old data', () async {
      final path = join(tempDir.path, 'tripmate.db');
      await createVersion3Database(path);

      final db = await TripDatabase.openAt(path);
      expect(await db.getVersion(), TripDatabase.schemaVersion);
      expect(await tableNames(db), contains('participants'));
      expect((await db.query('trips')).single['name'], 'Old trip');
      expect((await db.query('itinerary')).single['title'], 'Drive');
      expect((await db.query('expenses')).single['amount'], 9000);
      await db.close();
    });

    test('a fresh install creates all tables', () async {
      final db = await TripDatabase.openAt(join(tempDir.path, 'new.db'));
      expect(await db.getVersion(), TripDatabase.schemaVersion);
      expect(
        await tableNames(db),
        containsAll(['trips', 'itinerary', 'expenses', 'participants']),
      );
      await db.close();
    });
  });

  group('Participants in the database', () {
    late Database db;
    final tripDb = TripDatabase.instance;

    setUp(() async {
      db = await TripDatabase.openAt(join(tempDir.path, 'p.db'));
      TripDatabase.useDatabaseForTesting(db);
    });
    tearDown(() => db.close());

    Future<int> addTrip(String name) => tripDb.add(
      Trip(
        name: name,
        destination: 'Skardu',
        startDate: '2026-12-10',
        endDate: '2026-12-12',
        budget: 50000,
      ),
    );

    test('add, rename, delete, and keep trips separate', () async {
      final tripA = await addTrip('A');
      final tripB = await addTrip('B');
      final aliId = await tripDb.addParticipant(
        Participant(tripId: tripA, name: 'Ali'),
      );
      await tripDb.addParticipant(Participant(tripId: tripA, name: 'Sara'));
      await tripDb.addParticipant(Participant(tripId: tripB, name: 'Usman'));

      expect((await tripDb.getParticipants(tripA)).map((p) => p.name), [
        'Ali',
        'Sara',
      ]);
      expect((await tripDb.getParticipants(tripB)).map((p) => p.name), [
        'Usman',
      ]);

      await tripDb.updateParticipant(
        Participant(id: aliId, tripId: tripA, name: 'Ali Khan'),
      );
      expect((await tripDb.getParticipants(tripA)).first.name, 'Ali Khan');

      await tripDb.deleteParticipant(aliId);
      expect((await tripDb.getParticipants(tripA)).map((p) => p.name), [
        'Sara',
      ]);
    });

    test('deleting a trip removes its participants only', () async {
      final tripA = await addTrip('A');
      final tripB = await addTrip('B');
      await tripDb.addParticipant(Participant(tripId: tripA, name: 'Ali'));
      await tripDb.addParticipant(Participant(tripId: tripB, name: 'Usman'));

      await tripDb.delete(tripA);
      expect(await tripDb.getParticipants(tripA), isEmpty);
      expect(await tripDb.getParticipants(tripB), hasLength(1));
    });
  });

  group('NameDialog', () {
    /// Opens the dialog and returns a list that receives its result.
    Future<List<String?>> openDialog(
      WidgetTester tester, {
      String? initialName,
      List<String> otherNames = const [],
    }) async {
      final results = <String?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async => results.add(
                await showDialog<String>(
                  context: context,
                  builder: (_) => NameDialog(
                    initialName: initialName,
                    otherNames: otherNames,
                  ),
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

    testWidgets('rejects empty and duplicate names', (tester) async {
      final results = await openDialog(tester, otherNames: ['Ali']);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a name'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), ' ali ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('This name is already added'), findsOneWidget);
      expect(results, isEmpty);

      await tester.enterText(find.byType(TextFormField), '  Sara ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(results, ['Sara']);
    });

    testWidgets('renaming to the same name is allowed', (tester) async {
      final results = await openDialog(tester, initialName: 'Ali');
      expect(find.text('Rename person'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(results, ['Ali']);
    });
  });
}
