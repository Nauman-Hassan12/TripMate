import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Frozen copies of the tables each older app version created, so upgrade
/// tests start from exactly what was on a user's phone. Never edit these
/// when the app's schema changes; add a new step instead.
const _steps = <int, List<String>>{
  1: [
    'CREATE TABLE trips (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'name TEXT NOT NULL, destination TEXT NOT NULL, '
        'startDate TEXT NOT NULL, endDate TEXT NOT NULL, budget REAL NOT NULL)',
  ],
  2: [
    'CREATE TABLE itinerary (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'tripId INTEGER NOT NULL, day TEXT NOT NULL, time TEXT NOT NULL, '
        'title TEXT NOT NULL, notes TEXT NOT NULL)',
  ],
  3: [
    'CREATE TABLE expenses (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'tripId INTEGER NOT NULL, title TEXT NOT NULL, amount REAL NOT NULL, '
        'category TEXT NOT NULL, date TEXT NOT NULL, notes TEXT NOT NULL)',
  ],
  4: [
    'CREATE TABLE participants (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'tripId INTEGER NOT NULL, name TEXT NOT NULL)',
  ],
  5: [
    'ALTER TABLE expenses ADD COLUMN paidBy INTEGER',
    'CREATE TABLE expense_shares (expenseId INTEGER NOT NULL, '
        'participantId INTEGER NOT NULL, '
        'PRIMARY KEY (expenseId, participantId))',
  ],
  6: [
    'CREATE TABLE packing_items (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'tripId INTEGER NOT NULL, name TEXT NOT NULL, category TEXT NOT NULL, '
        'packed INTEGER NOT NULL DEFAULT 0)',
  ],
  7: [
    'CREATE TABLE bookings (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'tripId INTEGER NOT NULL, type TEXT NOT NULL, title TEXT NOT NULL, '
        'reference TEXT NOT NULL, date TEXT NOT NULL, time TEXT NOT NULL, '
        'notes TEXT NOT NULL)',
  ],
  8: ['ALTER TABLE trips ADD COLUMN photoPath TEXT'],
  9: [
    "ALTER TABLE expenses ADD COLUMN splitMethod TEXT NOT NULL "
        "DEFAULT 'equal' CHECK (splitMethod IN ('equal', 'amount', 'percent'))",
    'ALTER TABLE expense_shares ADD COLUMN amount INTEGER '
        'CHECK (amount IS NULL OR amount >= 0)',
    'ALTER TABLE expense_shares ADD COLUMN percent REAL',
  ],
  10: [
    "ALTER TABLE itinerary ADD COLUMN date TEXT NOT NULL DEFAULT ''",
    "ALTER TABLE itinerary ADD COLUMN endTime TEXT NOT NULL DEFAULT ''",
    "ALTER TABLE itinerary ADD COLUMN location TEXT NOT NULL DEFAULT ''",
  ],
};

/// Creates an empty database exactly as app version [version] (1–10) did.
Future<Database> createOldDatabase(String path, int version) => openDatabase(
  path,
  version: version,
  onCreate: (db, _) async {
    for (var v = 1; v <= version; v++) {
      for (final sql in _steps[v]!) {
        await db.execute(sql);
      }
    }
  },
);

/// Every table's columns (name, type, not-null, default) and every index,
/// for comparing a freshly created database with an upgraded one.
Future<Map<String, List<String>>> describeSchema(Database db) async {
  final indexes = await db.rawQuery(
    "SELECT name, sql FROM sqlite_master WHERE type = 'index' "
    'AND sql IS NOT NULL ORDER BY name',
  );
  final tables = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type = 'table' "
    "AND name NOT LIKE 'sqlite_%' AND name != 'android_metadata' ORDER BY name",
  );
  return {
    for (final t in tables)
      t['name'] as String: [
        for (final c in await db.rawQuery('PRAGMA table_info(${t['name']})'))
          '${c['name']} ${c['type']} ${c['notnull']} ${c['dflt_value']}',
      ],
    'indexes': [for (final i in indexes) '${i['name']}: ${i['sql']}'],
  };
}
