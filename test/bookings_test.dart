import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/main.dart';
import 'package:tripmate/models/booking.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/screens/booking_form_dialog.dart';
import 'package:tripmate/screens/bookings_screen.dart';

/// Builds a database exactly as version 6 of the app created it.
Future<void> createVersion6Database(String path) async {
  final db = await openDatabase(
    path,
    version: 6,
    onCreate: (db, _) async {
      for (final sql in [
        'CREATE TABLE trips (id INTEGER PRIMARY KEY AUTOINCREMENT, '
            'name TEXT NOT NULL, destination TEXT NOT NULL, '
            'startDate TEXT NOT NULL, endDate TEXT NOT NULL, '
            'budget REAL NOT NULL)',
        'CREATE TABLE itinerary (id INTEGER PRIMARY KEY AUTOINCREMENT, '
            'tripId INTEGER NOT NULL, day TEXT NOT NULL, time TEXT NOT NULL, '
            'title TEXT NOT NULL, notes TEXT NOT NULL)',
        'CREATE TABLE expenses (id INTEGER PRIMARY KEY AUTOINCREMENT, '
            'tripId INTEGER NOT NULL, title TEXT NOT NULL, '
            'amount REAL NOT NULL, category TEXT NOT NULL, '
            'date TEXT NOT NULL, notes TEXT NOT NULL, paidBy INTEGER)',
        'CREATE TABLE participants (id INTEGER PRIMARY KEY AUTOINCREMENT, '
            'tripId INTEGER NOT NULL, name TEXT NOT NULL)',
        'CREATE TABLE expense_shares (expenseId INTEGER NOT NULL, '
            'participantId INTEGER NOT NULL, '
            'PRIMARY KEY (expenseId, participantId))',
        'CREATE TABLE packing_items (id INTEGER PRIMARY KEY AUTOINCREMENT, '
            'tripId INTEGER NOT NULL, name TEXT NOT NULL, '
            'category TEXT NOT NULL, packed INTEGER NOT NULL DEFAULT 0)',
      ]) {
        await db.execute(sql);
      }
    },
  );
  await db.insert('trips', {
    'name': 'Murree',
    'destination': 'Murree',
    'startDate': '2026-12-20',
    'endDate': '2026-12-22',
    'budget': 25000,
  });
  await db.insert('packing_items', {
    'tripId': 1,
    'name': 'Gloves',
    'category': 'Clothes',
    'packed': 1,
  });
  await db.close();
}

Future<List<String>> columnsOf(Database db, String table) async =>
    (await db.rawQuery('PRAGMA table_info($table)'))
        .map((r) => r['name'] as String)
        .toList();

Future<void> settleDb(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }
}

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

const testTrip = Trip(
  name: 'Skardu trip',
  destination: 'Skardu',
  startDate: '2026-12-10',
  endDate: '2026-12-14',
  budget: 90000,
);

void main() {
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() => tempDir = Directory.systemTemp.createTempSync('tripmate_book'));
  tearDown(() => tempDir.deleteSync(recursive: true));

  group('Database v7 migration', () {
    test('upgrading from v6 adds bookings and keeps old data', () async {
      final path = join(tempDir.path, 'v6.db');
      await createVersion6Database(path);
      final db = await TripDatabase.openAt(path);
      expect(await db.getVersion(), TripDatabase.schemaVersion);
      expect(await columnsOf(db, 'bookings'), [
        'id',
        'tripId',
        'type',
        'title',
        'reference',
        'date',
        'time',
        'notes',
      ]);
      expect((await db.query('trips')).single['name'], 'Murree');
      expect((await db.query('packing_items')).single['packed'], 1);
      await db.close();
    });

    test('fresh install and upgraded database match', () async {
      final oldPath = join(tempDir.path, 'old.db');
      await createVersion6Database(oldPath);
      final upgraded = await TripDatabase.openAt(oldPath);
      final fresh = await TripDatabase.openAt(join(tempDir.path, 'new.db'));
      expect(
        await columnsOf(fresh, 'bookings'),
        await columnsOf(upgraded, 'bookings'),
      );
      await upgraded.close();
      await fresh.close();
    });
  });

  group('Booking order', () {
    Booking b(int id, String date, String time) => Booking(
      id: id,
      tripId: 1,
      type: 'Bus',
      title: 'B$id',
      date: date,
      time: time,
    );

    test('dated first by date and time, undated last', () {
      final list = [
        b(1, '', ''),
        b(2, '2026-12-12', '09:00'),
        b(3, '2026-12-10', '18:30'),
        b(4, '2026-12-10', ''),
        b(5, '', ''),
        b(6, '2026-12-10', '07:15'),
      ]..sort(compareBookings);
      expect(list.map((x) => x.id), [4, 6, 3, 2, 1, 5]);
    });

    test('model round trip keeps every field', () {
      const booking = Booking(
        id: 3,
        tripId: 2,
        type: 'Flight',
        title: 'PK-451',
        reference: 'XK9P2',
        date: '2026-12-10',
        time: '06:40',
        notes: 'Gate closes 06:20',
      );
      final back = Booking.fromMap(booking.toMap());
      expect(back.toMap(), booking.toMap());
    });
  });

  group('Bookings in the database', () {
    late Database db;
    final tripDb = TripDatabase.instance;

    setUp(() async {
      db = await TripDatabase.openAt(join(tempDir.path, 'b.db'));
      TripDatabase.useDatabaseForTesting(db);
    });
    tearDown(() => db.close());

    test('add, update, delete and list in date order', () async {
      final tripId = await tripDb.add(testTrip);
      final hotel = await tripDb.addBooking(
        Booking(
          tripId: tripId,
          type: 'Hotel',
          title: 'Shangrila',
          date: '2026-12-11',
        ),
      );
      await tripDb.addBooking(
        Booking(
          tripId: tripId,
          type: 'Flight',
          title: 'PK-451',
          date: '2026-12-10',
          time: '06:40',
        ),
      );
      expect((await tripDb.getBookings(tripId)).map((b) => b.title), [
        'PK-451',
        'Shangrila',
      ]);

      final saved = (await tripDb.getBookings(tripId))
          .firstWhere((b) => b.id == hotel);
      await tripDb.updateBooking(
        Booking(
          id: saved.id,
          tripId: tripId,
          type: 'Hotel',
          title: 'Shangrila Resort',
          reference: 'R-778',
          date: '2026-12-09',
        ),
      );
      final list = await tripDb.getBookings(tripId);
      expect(list.first.title, 'Shangrila Resort');
      expect(list.first.reference, 'R-778');

      await tripDb.deleteBooking(hotel);
      expect((await tripDb.getBookings(tripId)).single.title, 'PK-451');
    });

    test('deleting a trip deletes its bookings only', () async {
      final a = await tripDb.add(testTrip);
      final b = await tripDb.add(testTrip);
      await tripDb.addBooking(Booking(tripId: a, type: 'Bus', title: 'A'));
      await tripDb.addBooking(Booking(tripId: b, type: 'Bus', title: 'B'));
      await tripDb.delete(a);
      expect(
        await db.query('bookings', where: 'tripId = ?', whereArgs: [a]),
        isEmpty,
      );
      expect((await tripDb.getBookings(b)).single.title, 'B');
    });
  });

  group('BookingFormDialog', () {
    testWidgets('title is required', (tester) async {
      final results = await openDialog(
        tester,
        const BookingFormDialog(tripId: 1),
      );
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(find.text('Enter a title'), findsOneWidget);
      expect(results, isEmpty);
    });

    testWidgets('returns a trimmed booking without date or time', (
      tester,
    ) async {
      final results = await openDialog(
        tester,
        const BookingFormDialog(tripId: 4),
      );
      await tester.enterText(find.byType(TextFormField).at(0), ' Daewoo ');
      await tester.enterText(find.byType(TextFormField).at(1), ' S-12 ');
      await tester.tap(find.text('Hotel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bus').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final b = results.single as Booking;
      expect(
        (b.tripId, b.type, b.title, b.reference),
        (4, 'Bus', 'Daewoo', 'S-12'),
      );
      expect((b.date, b.time), ('', ''));
    });

    testWidgets('editing shows the saved date and it can be cleared', (
      tester,
    ) async {
      final results = await openDialog(
        tester,
        const BookingFormDialog(
          tripId: 1,
          booking: Booking(
            id: 8,
            tripId: 1,
            type: 'Train',
            title: 'Green Line',
            date: '2026-12-10',
            time: '18:00',
          ),
        ),
      );
      expect(find.text('10 Dec 2026'), findsOneWidget);
      expect(find.text('6:00 PM'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear date'));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final b = results.single as Booking;
      expect((b.id, b.type, b.date, b.time), (8, 'Train', '', '18:00'));
    });
  });

  group('Bookings screen', () {
    late Database db;
    late int tripId;

    setUp(() async {
      db = await TripDatabase.openAt(join(tempDir.path, 'ui.db'));
      TripDatabase.useDatabaseForTesting(db);
      tripId = await TripDatabase.instance.add(testTrip);
    });
    tearDown(() => db.close());

    void phoneSize(WidgetTester tester) {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Future<Trip> savedTrip(WidgetTester tester) async =>
        (await tester.runAsync(() => TripDatabase.instance.getTrips()))!.single;

    testWidgets('empty state', (tester) async {
      final trip = await savedTrip(tester);
      await tester.pumpWidget(MaterialApp(home: BookingsScreen(trip: trip)));
      await settleDb(tester);
      expect(find.textContaining('No bookings yet'), findsOneWidget);
    });

    testWidgets('shows bookings in date order and fits a phone', (
      tester,
    ) async {
      phoneSize(tester);
      await tester.runAsync(() async {
        await TripDatabase.instance.addBooking(
          Booking(
            tripId: tripId,
            type: 'Hotel',
            title: 'Hotel One Skardu with a very long name for testing',
            reference: 'CONF-123456789',
            date: '2026-12-11',
            notes: 'Near the bazaar, call 0300-0000000 on arrival',
          ),
        );
        await TripDatabase.instance.addBooking(
          Booking(
            tripId: tripId,
            type: 'Flight',
            title: 'PK-451',
            date: '2026-12-10',
            time: '06:40',
          ),
        );
      });
      final trip = await savedTrip(tester);
      await tester.pumpWidget(MaterialApp(home: BookingsScreen(trip: trip)));
      await settleDb(tester);

      expect(find.text('Flight · 10 Dec 2026 · 6:40 AM'), findsOneWidget);
      expect(find.text('Ref: CONF-123456789'), findsOneWidget);
      final flightY = tester.getTopLeft(find.text('PK-451')).dy;
      final hotelY = tester
          .getTopLeft(find.textContaining('Hotel One Skardu'))
          .dy;
      expect(flightY, lessThan(hotelY));
      expect(tester.takeException(), isNull);
    });

    testWidgets('trip menu opens bookings', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(const TripMate());
      await settleDb(tester);
      await tester.tap(find.byTooltip('Trip options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bookings'));
      await settleDb(tester);
      await tester.pumpAndSettle();
      expect(find.text('Skardu trip bookings'), findsOneWidget);
    });
  });
}
