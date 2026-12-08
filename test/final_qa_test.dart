import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/models/booking.dart';
import 'package:tripmate/models/expense.dart';
import 'package:tripmate/models/itinerary_item.dart';
import 'package:tripmate/models/packing_item.dart';
import 'package:tripmate/models/participant.dart';
import 'package:tripmate/models/trip.dart';

/// Every table the app uses, and the column that links it to a trip.
const tripTables = {
  'itinerary': 'tripId',
  'expenses': 'tripId',
  'participants': 'tripId',
  'packing_items': 'tripId',
  'bookings': 'tripId',
};

const allTables = [
  'trips',
  ...['itinerary', 'expenses', 'participants', 'packing_items', 'bookings'],
  'expense_shares',
];

Future<Map<String, String>> schemaOf(Database db) async {
  final rows = await db.query(
    'sqlite_master',
    where:
        "type = 'table' AND name NOT LIKE 'sqlite_%' "
        "AND name != 'android_metadata'",
  );
  return {
    for (final r in rows)
      r['name'] as String: (await db.rawQuery(
        'PRAGMA table_info(${r['name']})',
      )).map((c) => '${c['name']} ${c['type']} ${c['notnull']}').join(', '),
  };
}

void main() {
  late Directory dir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() => dir = Directory.systemTemp.createTempSync('tripmate_qa'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('the first version (v1) upgrades all the way and keeps its trip', () async {
    final path = join(dir.path, 'v1.db');
    final v1 = await openDatabase(
      path,
      version: 1,
      onCreate: (db, _) => db.execute(
        'CREATE TABLE trips (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'name TEXT NOT NULL, destination TEXT NOT NULL, '
        'startDate TEXT NOT NULL, endDate TEXT NOT NULL, budget REAL NOT NULL)',
      ),
    );
    await v1.insert('trips', {
      'name': 'First ever trip',
      'destination': 'Lahore',
      'startDate': 'Not set',
      'endDate': 'Not set',
      'budget': 10000,
    });
    await v1.close();

    final upgraded = await TripDatabase.openAt(path);
    final fresh = await TripDatabase.openAt(join(dir.path, 'fresh.db'));
    expect(await upgraded.getVersion(), TripDatabase.schemaVersion);
    expect((await upgraded.query('trips')).single['name'], 'First ever trip');

    // A fresh install and a fully upgraded database are identical.
    final upgradedSchema = await schemaOf(upgraded);
    expect(upgradedSchema.keys, containsAll(allTables));
    expect(await schemaOf(fresh), upgradedSchema);
    await upgraded.close();
    await fresh.close();
  });

  test('deleting a trip leaves no orphan rows and keeps other trips', () async {
    final db = await TripDatabase.openAt(join(dir.path, 'qa.db'));
    TripDatabase.useDatabaseForTesting(db);
    final t = TripDatabase.instance;

    Future<int> fullTrip(String name) async {
      final id = await t.add(
        Trip(
          name: name,
          destination: 'Gilgit',
          startDate: '2026-12-10',
          endDate: '2026-12-12',
          budget: 40000,
        ),
      );
      final ali = await t.addParticipant(Participant(tripId: id, name: 'Ali'));
      final sara = await t.addParticipant(
        Participant(tripId: id, name: 'Sara'),
      );
      await t.addItem(
        ItineraryItem(
          tripId: id,
          day: 'Day 1',
          time: '09:00',
          title: 'Drive',
          notes: '',
        ),
      );
      await t.addExpense(
        Expense(
          tripId: id,
          title: 'Dinner',
          amount: 3000,
          category: 'Food',
          date: '2026-12-10',
          paidBy: ali,
          sharedWith: [ali, sara],
        ),
      );
      await t.addPackingItem(
        PackingItem(tripId: id, name: 'Jacket', category: 'Clothes'),
      );
      await t.addBooking(Booking(tripId: id, type: 'Hotel', title: 'Inn'));
      return id;
    }

    final gone = await fullTrip('Delete me');
    final kept = await fullTrip('Keep me');
    await t.delete(gone);

    expect((await db.query('trips')).single['name'], 'Keep me');
    for (final MapEntry(key: table, value: column) in tripTables.entries) {
      expect(
        await db.query(table, where: '$column = ?', whereArgs: [gone]),
        isEmpty,
        reason: '$table still has rows for the deleted trip',
      );
      expect(
        await db.query(table, where: '$column = ?', whereArgs: [kept]),
        isNotEmpty,
        reason: '$table lost rows of the other trip',
      );
    }
    // Every share still points at an existing expense.
    final orphanShares = await db.rawQuery(
      'SELECT * FROM expense_shares WHERE expenseId NOT IN '
      '(SELECT id FROM expenses)',
    );
    expect(orphanShares, isEmpty);
    expect(await db.query('expense_shares'), hasLength(2));
    await db.close();
  });
}
