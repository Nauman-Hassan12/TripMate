import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/trip.dart';
import '../models/itinerary_item.dart';
import '../models/expense.dart';

class TripDatabase {
  TripDatabase._();

  static final instance = TripDatabase._();
  static Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();

    _db = await openDatabase(
      join(dir, 'tripmate.db'),
      version: 3,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE trips (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            destination TEXT NOT NULL,
            startDate TEXT NOT NULL,
            endDate TEXT NOT NULL,
            budget REAL NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE itinerary (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            tripId INTEGER NOT NULL,
            day TEXT NOT NULL,
            time TEXT NOT NULL,
            title TEXT NOT NULL,
            notes TEXT NOT NULL
          )
        ''');
        await db.execute(_createExpensesTable);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE itinerary (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              tripId INTEGER NOT NULL,
              day TEXT NOT NULL,
              time TEXT NOT NULL,
              title TEXT NOT NULL,
              notes TEXT NOT NULL
            )
          ''');
        }
        if (oldVersion < 3) {
          await db.execute(_createExpensesTable);
        }
      },
    );
    return _db!;
  }

  static const String _createExpensesTable = '''
    CREATE TABLE expenses (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      tripId INTEGER NOT NULL,
      title TEXT NOT NULL,
      amount REAL NOT NULL,
      category TEXT NOT NULL,
      date TEXT NOT NULL,
      notes TEXT NOT NULL
    )
  ''';

  Future<List<Trip>> getTrips() async => (await (await database).query(
    'trips',
    orderBy: 'id DESC',
  )).map(Trip.fromMap).toList();

  Future<int> add(Trip trip) async =>
      (await database).insert('trips', trip.toMap());

  Future<int> update(Trip trip) async => (await database).update(
    'trips',
    trip.toMap(),
    where: 'id = ?',
    whereArgs: [trip.id],
  );

  /// Deletes a trip and its child rows in one transaction, so a failure
  /// part-way through cannot leave orphaned itinerary or expense rows.
  Future<int> delete(int id) async {
    final db = await database;
    return db.transaction((txn) async {
      await txn.delete('expenses', where: 'tripId = ?', whereArgs: [id]);
      await txn.delete('itinerary', where: 'tripId = ?', whereArgs: [id]);
      return txn.delete('trips', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<List<ItineraryItem>> getItems(int tripId) async =>
      (await (await database).query(
        'itinerary',
        where: 'tripId = ?',
        whereArgs: [tripId],
        orderBy: 'day,time',
      )).map(ItineraryItem.fromMap).toList();

  Future<int> addItem(ItineraryItem item) async =>
      (await database).insert('itinerary', item.toMap());

  Future<int> updateItem(ItineraryItem item) async => (await database).update(
    'itinerary',
    item.toMap(),
    where: 'id = ?',
    whereArgs: [item.id],
  );

  Future<int> deleteItem(int id) async =>
      (await database).delete('itinerary', where: 'id = ?', whereArgs: [id]);

  Future<List<Expense>> getExpenses(int tripId) async =>
      (await (await database).query(
        'expenses',
        where: 'tripId = ?',
        whereArgs: [tripId],
        orderBy: 'date DESC, id DESC',
      )).map(Expense.fromMap).toList();

  Future<int> addExpense(Expense expense) async =>
      (await database).insert('expenses', expense.toMap());

  Future<int> updateExpense(Expense expense) async => (await database).update(
    'expenses',
    expense.toMap(),
    where: 'id = ?',
    whereArgs: [expense.id],
  );

  Future<int> deleteExpense(int id) async =>
      (await database).delete('expenses', where: 'id = ?', whereArgs: [id]);
}
