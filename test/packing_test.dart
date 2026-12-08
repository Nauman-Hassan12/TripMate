import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/main.dart';
import 'package:tripmate/models/packing_item.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/screens/packing_item_dialog.dart';
import 'package:tripmate/screens/packing_screen.dart';

/// Builds a database exactly as version 5 of the app created it.
Future<void> createVersion5Database(String path) async {
  final db = await openDatabase(
    path,
    version: 5,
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
        'category TEXT NOT NULL, date TEXT NOT NULL, notes TEXT NOT NULL, '
        'paidBy INTEGER)',
      );
      await db.execute(
        'CREATE TABLE participants (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'tripId INTEGER NOT NULL, name TEXT NOT NULL)',
      );
      await db.execute(
        'CREATE TABLE expense_shares (expenseId INTEGER NOT NULL, '
        'participantId INTEGER NOT NULL, '
        'PRIMARY KEY (expenseId, participantId))',
      );
    },
  );
  await db.insert('trips', {
    'name': 'Swat weekend',
    'destination': 'Kalam',
    'startDate': '2026-07-01',
    'endDate': '2026-07-03',
    'budget': 40000,
  });
  await db.insert('participants', {'tripId': 1, 'name': 'Ali'});
  await db.insert('expenses', {
    'tripId': 1,
    'title': 'Hotel',
    'amount': 12000,
    'category': 'Stay',
    'date': '2026-07-01',
    'notes': '',
    'paidBy': 1,
  });
  await db.insert('expense_shares', {'expenseId': 1, 'participantId': 1});
  await db.close();
}

Future<List<String>> columnsOf(Database db, String table) async =>
    (await db.rawQuery('PRAGMA table_info($table)'))
        .map((r) => r['name'] as String)
        .toList();

/// Lets real database work (which runs outside the test clock) finish.
Future<void> settleDb(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }
}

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

const testTrip = Trip(
  name: 'Naran trip',
  destination: 'Naran',
  startDate: '2026-12-10',
  endDate: '2026-12-12',
  budget: 30000,
);

void main() {
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() => tempDir = Directory.systemTemp.createTempSync('tripmate_pack'));
  tearDown(() => tempDir.deleteSync(recursive: true));

  group('Database v6 migration', () {
    test('upgrading from v5 adds packing_items and keeps old data', () async {
      final path = join(tempDir.path, 'v5.db');
      await createVersion5Database(path);

      final db = await TripDatabase.openAt(path);
      expect(await db.getVersion(), TripDatabase.schemaVersion);
      expect(await columnsOf(db, 'packing_items'), [
        'id',
        'tripId',
        'name',
        'category',
        'packed',
      ]);
      expect((await db.query('packing_items')), isEmpty);
      expect((await db.query('trips')).single['name'], 'Swat weekend');
      expect((await db.query('participants')).single['name'], 'Ali');
      final expense = (await db.query('expenses')).single;
      expect(expense['amount'], 12000);
      expect(expense['paidBy'], 1);
      expect(await db.query('expense_shares'), hasLength(1));
      await db.close();
    });

    test('fresh install and upgraded database match', () async {
      final oldPath = join(tempDir.path, 'old.db');
      await createVersion5Database(oldPath);
      final upgraded = await TripDatabase.openAt(oldPath);
      final fresh = await TripDatabase.openAt(join(tempDir.path, 'new.db'));
      expect(
        await columnsOf(fresh, 'packing_items'),
        await columnsOf(upgraded, 'packing_items'),
      );
      await upgraded.close();
      await fresh.close();
    });
  });

  group('PackingItem model', () {
    test('packed is stored as 0/1 and read back as a bool', () {
      const item = PackingItem(
        id: 4,
        tripId: 2,
        name: 'Jacket',
        category: 'Clothes',
        packed: true,
      );
      expect(item.toMap()['packed'], 1);
      final back = PackingItem.fromMap(item.toMap());
      expect(back.packed, isTrue);
      expect(back.name, 'Jacket');
      expect(
        PackingItem.fromMap(item.copyWith(packed: false).toMap()).packed,
        isFalse,
      );
    });

    test('common items all use a known category and have unique names', () {
      for (final (_, category) in commonPackingItems) {
        expect(packingCategories, contains(category));
      }
      final names = commonPackingItems.map((e) => e.$1.toLowerCase()).toSet();
      expect(names.length, commonPackingItems.length);
    });
  });

  group('Packing items in the database', () {
    late Database db;
    final tripDb = TripDatabase.instance;

    setUp(() async {
      db = await TripDatabase.openAt(join(tempDir.path, 'p.db'));
      TripDatabase.useDatabaseForTesting(db);
    });
    tearDown(() => db.close());

    test('add, tick, untick all and remove', () async {
      final tripId = await tripDb.add(testTrip);
      final id = await tripDb.addPackingItem(
        PackingItem(tripId: tripId, name: 'Shawl', category: 'Clothes'),
      );
      await tripDb.addPackingItems([
        PackingItem(tripId: tripId, name: 'Charger', category: 'Electronics'),
        PackingItem(tripId: tripId, name: 'CNIC', category: 'Documents'),
      ]);
      var items = await tripDb.getPackingItems(tripId);
      expect(items.map((i) => i.name), ['Shawl', 'Charger', 'CNIC']);
      expect(items.every((i) => !i.packed), isTrue);

      await tripDb.updatePackingItem(items[0].copyWith(packed: true));
      await tripDb.updatePackingItem(items[1].copyWith(packed: true));
      items = await tripDb.getPackingItems(tripId);
      expect(items.where((i) => i.packed), hasLength(2));

      await tripDb.unpackAll(tripId);
      items = await tripDb.getPackingItems(tripId);
      expect(items.any((i) => i.packed), isFalse);

      await tripDb.deletePackingItem(id);
      expect(await tripDb.getPackingItems(tripId), hasLength(2));
    });

    test(
      'lists are kept per trip, and deleting a trip removes its list',
      () async {
        final a = await tripDb.add(testTrip);
        final b = await tripDb.add(testTrip);
        await tripDb.addPackingItem(
          PackingItem(tripId: a, name: 'Torch', category: 'Other'),
        );
        await tripDb.addPackingItem(
          PackingItem(tripId: b, name: 'Gloves', category: 'Clothes'),
        );
        await tripDb.unpackAll(a); // must not touch trip b
        expect((await tripDb.getPackingItems(a)).single.name, 'Torch');

        await tripDb.delete(a);
        expect(
          await db.query('packing_items', where: 'tripId = ?', whereArgs: [a]),
          isEmpty,
        );
        expect((await tripDb.getPackingItems(b)).single.name, 'Gloves');
      },
    );
  });

  group('PackingItemDialog', () {
    testWidgets('rejects empty and duplicate names', (tester) async {
      final results = await openDialog(
        tester,
        const PackingItemDialog(tripId: 1, otherNames: ['Power bank']),
      );
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(find.text('Enter an item'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), '  power BANK ');
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(find.text('This item is already on the list'), findsOneWidget);
      expect(results, isEmpty);
    });

    testWidgets('returns a trimmed item with the chosen category', (
      tester,
    ) async {
      final results = await openDialog(
        tester,
        const PackingItemDialog(tripId: 7),
      );
      await tester.enterText(find.byType(TextFormField), '  Sunglasses ');
      await tester.tap(find.text('Other'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clothes').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final item = results.single as PackingItem;
      expect(item.name, 'Sunglasses');
      expect(item.category, 'Clothes');
      expect(item.tripId, 7);
      expect(item.packed, isFalse);
    });

    testWidgets('editing keeps id and packed state', (tester) async {
      final results = await openDialog(
        tester,
        const PackingItemDialog(
          tripId: 1,
          item: PackingItem(
            id: 9,
            tripId: 1,
            name: 'Cap',
            category: 'Clothes',
            packed: true,
          ),
        ),
      );
      expect(find.text('Edit item'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'Sun cap');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final item = results.single as PackingItem;
      expect((item.id, item.name, item.packed), (9, 'Sun cap', true));
    });
  });

  group('Packing screen', () {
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

    testWidgets('empty list, common items, ticking and progress', (
      tester,
    ) async {
      phoneSize(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: PackingScreen(tripId: tripId, tripName: 'Naran'),
        ),
      );
      await settleDb(tester);
      expect(find.text('Nothing on the packing list yet.'), findsOneWidget);

      await tester.tap(find.text('Add common items'));
      await settleDb(tester);
      final total = commonPackingItems.length;
      expect(find.text('0 of $total packed'), findsOneWidget);
      expect(find.text('Documents'), findsOneWidget); // category header
      expect(tester.takeException(), isNull); // no overflow at 360dp

      await tester.tap(find.text('CNIC / ID card'));
      await settleDb(tester);
      expect(find.text('1 of $total packed'), findsOneWidget);
      final saved = (await tester.runAsync(
        () => TripDatabase.instance.getPackingItems(tripId),
      ))!;
      expect(
        saved.firstWhere((i) => i.name == 'CNIC / ID card').packed,
        isTrue,
      );

      // Adding common items again adds nothing new.
      await tester.tap(find.byTooltip('Packing options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add common items'));
      await settleDb(tester);
      await tester.pump(const Duration(seconds: 1)); // old message fades out
      expect(
        find.text('All common items are already on the list'),
        findsOneWidget,
      );
      expect(find.text('1 of $total packed'), findsOneWidget);
    });

    testWidgets('shows "All packed!" when everything is ticked', (
      tester,
    ) async {
      await tester.runAsync(
        () => TripDatabase.instance.addPackingItems([
          PackingItem(
            tripId: tripId,
            name: 'Jacket',
            category: 'Clothes',
            packed: true,
          ),
          PackingItem(
            tripId: tripId,
            name: 'Old item',
            category: 'Removed category',
            packed: true,
          ),
        ]),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PackingScreen(tripId: tripId, tripName: 'Naran'),
        ),
      );
      await settleDb(tester);
      expect(find.text('All packed!'), findsOneWidget);
      // An unknown category is shown under "Other" instead of being lost.
      expect(find.text('Other'), findsOneWidget);
      expect(find.text('Old item'), findsOneWidget);
    });

    testWidgets('the trip card opens the packing list', (tester) async {
      phoneSize(tester);
      await tester.pumpWidget(const TripMate());
      await settleDb(tester);
      await tester.tap(find.text('Packing'));
      await settleDb(tester);
      await tester.pumpAndSettle();
      expect(find.text('Naran trip packing'), findsOneWidget);
    });
  });
}
