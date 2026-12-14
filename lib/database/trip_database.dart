import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/booking.dart';
import '../models/expense.dart';
import '../models/itinerary_item.dart';
import '../models/packing_item.dart';
import '../models/participant.dart';
import '../models/search_filters.dart';
import '../models/trip.dart';
import '../utils/itinerary_dates.dart';
import '../utils/settlement.dart';

class TripDatabase {
  TripDatabase._();

  static final instance = TripDatabase._();
  static Database? _db;

  static Future<Database>? _opening;

  /// The latest database version. Raise it when adding an upgrade step.
  static const schemaVersion = 11;

  /// Opens the database once. If several screens ask at the same moment,
  /// they all wait for the same open instead of opening it twice.
  Future<Database> get database async {
    if (_db != null) return _db!;
    _opening ??= getDatabasesPath().then(
      (dir) => openAt(join(dir, 'tripmate.db')),
    );
    try {
      _db = await _opening!;
    } catch (_) {
      _opening = null; // allow a retry after a failed open
      rethrow;
    }
    return _db!;
  }

  /// Lets tests use a temporary database instead of the app's real one.
  @visibleForTesting
  static void useDatabaseForTesting(Database db) => _db = db;

  /// Schema history:
  ///   v1 trips
  ///   v2 + itinerary
  ///   v3 + expenses
  ///   v4 + participants (group expense splitting, part 1)
  ///   v5 + expenses.paidBy column, + expense_shares table (part 2)
  ///   v6 + packing_items (packing checklist)
  ///   v7 + bookings (hotel, transport and other reservations)
  ///   v8 + trips.photoPath column (optional cover photo)
  ///   v9 + expenses.splitMethod, + expense_shares.amount and .percent
  ///        (unequal splits: custom amounts and percentages)
  ///   v10 + itinerary.date, .endTime, .location (calendar itinerary);
  ///        old "Day N" labels are matched to real trip dates
  ///   v11 + indexes on the columns used to load and search a trip's data
  /// Every step only adds tables or nullable columns, so existing rows are
  /// kept. A fresh install creates v1 and then runs the same steps, so new
  /// and upgraded databases always end up identical.
  @visibleForTesting
  static Future<Database> openAt(String path) => openDatabase(
    path,
    version: schemaVersion,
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
      await _upgrade(db, 1);
    },
    onUpgrade: (db, oldVersion, newVersion) => _upgrade(db, oldVersion),
  );

  /// Brings a database from [oldVersion] up to the latest version.
  static Future<void> _upgrade(Database db, int oldVersion) async {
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
      await db.execute('''
        CREATE TABLE expenses (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          tripId INTEGER NOT NULL,
          title TEXT NOT NULL,
          amount REAL NOT NULL,
          category TEXT NOT NULL,
          date TEXT NOT NULL,
          notes TEXT NOT NULL
        )
      ''');
    }
    if (oldVersion < 4) {
      await db.execute('''
        CREATE TABLE participants (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          tripId INTEGER NOT NULL,
          name TEXT NOT NULL
        )
      ''');
    }
    if (oldVersion < 5) {
      // Existing expenses get paidBy = NULL, meaning "not split".
      await db.execute('ALTER TABLE expenses ADD COLUMN paidBy INTEGER');
      await db.execute('''
        CREATE TABLE expense_shares (
          expenseId INTEGER NOT NULL,
          participantId INTEGER NOT NULL,
          PRIMARY KEY (expenseId, participantId)
        )
      ''');
    }
    if (oldVersion < 6) {
      await db.execute('''
        CREATE TABLE packing_items (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          tripId INTEGER NOT NULL,
          name TEXT NOT NULL,
          category TEXT NOT NULL,
          packed INTEGER NOT NULL DEFAULT 0
        )
      ''');
    }
    if (oldVersion < 7) {
      await db.execute('''
        CREATE TABLE bookings (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          tripId INTEGER NOT NULL,
          type TEXT NOT NULL,
          title TEXT NOT NULL,
          reference TEXT NOT NULL,
          date TEXT NOT NULL,
          time TEXT NOT NULL,
          notes TEXT NOT NULL
        )
      ''');
    }
    if (oldVersion < 8) {
      // Existing trips get NULL, meaning "show the painted landscape".
      await db.execute('ALTER TABLE trips ADD COLUMN photoPath TEXT');
    }
    if (oldVersion < 9) {
      // Existing expenses become 'equal' splits, which is what they were.
      await db.execute(
        "ALTER TABLE expenses ADD COLUMN splitMethod TEXT NOT NULL "
        "DEFAULT 'equal' CHECK (splitMethod IN ('equal', 'amount', 'percent'))",
      );
      // Each person's part in paisa, and their percentage for a
      // percentage split (NULL otherwise).
      await db.execute(
        'ALTER TABLE expense_shares ADD COLUMN amount INTEGER '
        'CHECK (amount IS NULL OR amount >= 0)',
      );
      await db.execute('ALTER TABLE expense_shares ADD COLUMN percent REAL');
      await fillEqualShareAmounts(db);
    }
    if (oldVersion < 10) {
      // '' means "not scheduled"; the old day label is kept as it was.
      await db.execute(
        "ALTER TABLE itinerary ADD COLUMN date TEXT NOT NULL DEFAULT ''",
      );
      await db.execute(
        "ALTER TABLE itinerary ADD COLUMN endTime TEXT NOT NULL DEFAULT ''",
      );
      await db.execute(
        "ALTER TABLE itinerary ADD COLUMN location TEXT NOT NULL DEFAULT ''",
      );
      await mapLegacyItineraryDates(db);
    }
    if (oldVersion < 11) {
      // Indexes only speed up lookups; they change no data.
      for (final sql in const [
        'CREATE INDEX idx_expenses_trip ON expenses (tripId, date)',
        'CREATE INDEX idx_itinerary_trip ON itinerary (tripId, date)',
        'CREATE INDEX idx_bookings_trip ON bookings (tripId, date)',
        'CREATE INDEX idx_participants_trip ON participants (tripId)',
        'CREATE INDEX idx_packing_trip ON packing_items (tripId)',
        'CREATE INDEX idx_shares_person ON expense_shares (participantId)',
      ]) {
        await db.execute(sql);
      }
    }
  }

  /// Gives activities saved before v10 a real date: "Day 3" becomes the
  /// trip's third date. Labels that cannot be matched safely (no number,
  /// beyond the trip's length, or a trip without dates) stay unscheduled
  /// and are shown in their own "Not scheduled" group, never deleted.
  @visibleForTesting
  static Future<void> mapLegacyItineraryDates(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT i.id, i.day, t.startDate, t.endDate FROM itinerary i '
      "JOIN trips t ON t.id = i.tripId WHERE i.date = ''",
    );
    for (final r in rows) {
      final date = legacyDayToDate(
        r['day'] as String,
        r['startDate'] as String,
        r['endDate'] as String,
      );
      if (date.isEmpty) continue;
      await db.update(
        'itinerary',
        {'date': date},
        where: 'id = ?',
        whereArgs: [r['id']],
      );
    }
  }

  /// Writes the exact equal-split amount into every share that has none
  /// (shares saved before v9). Uses the same rule as the balances screen,
  /// so the totals shown before and after the upgrade are identical.
  @visibleForTesting
  static Future<void> fillEqualShareAmounts(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      'SELECT s.expenseId, s.participantId, e.amount FROM expense_shares s '
      'JOIN expenses e ON e.id = s.expenseId WHERE s.amount IS NULL '
      'ORDER BY s.expenseId, s.participantId',
    );
    final byExpense = <int, List<int>>{};
    final totals = <int, int>{};
    for (final r in rows) {
      final id = r['expenseId'] as int;
      byExpense.putIfAbsent(id, () => []).add(r['participantId'] as int);
      totals[id] = toPaisa((r['amount'] as num).toDouble());
    }
    for (final entry in byExpense.entries) {
      final parts = equalShares(totals[entry.key]!, entry.value);
      for (final MapEntry(key: pid, value: part) in parts.entries) {
        await db.update(
          'expense_shares',
          {'amount': part},
          where: 'expenseId = ? AND participantId = ?',
          whereArgs: [entry.key, pid],
        );
      }
    }
  }

  Future<List<Trip>> getTrips() async => (await (await database).query(
    'trips',
    orderBy: 'id DESC',
  )).map(Trip.fromMap).toList();

  Future<int> add(Trip trip) async =>
      (await database).insert('trips', trip.toMap());

  /// Saves a changed trip. Activities listed in [unschedule] (ones that
  /// fall outside new dates) are moved to "Not scheduled" in the same
  /// transaction, so the trip and its plan always agree.
  Future<int> update(Trip trip, {List<int> unschedule = const []}) async =>
      (await database).transaction((txn) async {
        for (final id in unschedule) {
          await txn.update(
            'itinerary',
            {'date': '', 'day': ''},
            where: 'id = ? AND tripId = ?',
            whereArgs: [id, trip.id],
          );
        }
        // The saved "Day N" labels follow the new start date.
        final rows = await txn.query(
          'itinerary',
          columns: ['id', 'date'],
          where: "tripId = ? AND date != ''",
          whereArgs: [trip.id],
        );
        for (final r in rows) {
          await txn.update(
            'itinerary',
            {'day': dayLabelFor(r['date'] as String, trip)},
            where: 'id = ?',
            whereArgs: [r['id']],
          );
        }
        return txn.update(
          'trips',
          trip.toMap(),
          where: 'id = ?',
          whereArgs: [trip.id],
        );
      });

  /// Deletes a trip and its child rows in one transaction, so a failure
  /// part-way through cannot leave orphaned itinerary or expense rows.
  Future<int> delete(int id) async {
    final db = await database;
    return db.transaction((txn) async {
      await txn.delete(
        'expense_shares',
        where: 'expenseId IN (SELECT id FROM expenses WHERE tripId = ?)',
        whereArgs: [id],
      );
      await txn.delete('expenses', where: 'tripId = ?', whereArgs: [id]);
      await txn.delete('itinerary', where: 'tripId = ?', whereArgs: [id]);
      await txn.delete('participants', where: 'tripId = ?', whereArgs: [id]);
      await txn.delete('packing_items', where: 'tripId = ?', whereArgs: [id]);
      await txn.delete('bookings', where: 'tripId = ?', whereArgs: [id]);
      return txn.delete('trips', where: 'id = ?', whereArgs: [id]);
    });
  }

  /// A trip's activities in calendar order ([compareActivities]).
  Future<List<ItineraryItem>> getItems(int tripId) async =>
      (await (await database).query(
        'itinerary',
        where: 'tripId = ?',
        whereArgs: [tripId],
      )).map(ItineraryItem.fromMap).toList()..sort(compareActivities);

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

  /// Loads a trip's expenses together with who shares each one.
  Future<List<Expense>> getExpenses(int tripId) async {
    final db = await database;
    final rows = await db.query(
      'expenses',
      where: 'tripId = ?',
      whereArgs: [tripId],
      orderBy: 'date DESC, id DESC',
    );
    return _withShares(
      db,
      rows,
      'JOIN expenses e ON e.id = s.expenseId WHERE e.tripId = ?',
      [tripId],
    );
  }

  /// Turns `expenses` rows into [Expense] objects, loading who shares each
  /// one (and their amounts or percentages) with one extra query.
  static Future<List<Expense>> _withShares(
    DatabaseExecutor db,
    List<Map<String, Object?>> rows,
    String shareFilter,
    List<Object?> args,
  ) async {
    final shareRows = await db.rawQuery(
      'SELECT s.expenseId, s.participantId, s.amount, s.percent '
      'FROM expense_shares s $shareFilter ORDER BY s.participantId',
      args,
    );
    final ids = <int, List<int>>{};
    final amounts = <int, Map<int, int>>{};
    final percents = <int, Map<int, double>>{};
    for (final r in shareRows) {
      final e = r['expenseId'] as int, p = r['participantId'] as int;
      ids.putIfAbsent(e, () => []).add(p);
      if (r['amount'] case final int a) amounts.putIfAbsent(e, () => {})[p] = a;
      if (r['percent'] case final num pc) {
        percents.putIfAbsent(e, () => {})[p] = pc.toDouble();
      }
    }
    return rows
        .map(
          (r) => Expense.fromMap(
            r,
            sharedWith: ids[r['id']] ?? [],
            shareAmounts: amounts[r['id']] ?? {},
            sharePercents: percents[r['id']] ?? {},
          ),
        )
        .toList();
  }

  /// Saves the expense and its shares together, so they never get out of step.
  Future<int> addExpense(Expense expense) async =>
      (await database).transaction((txn) async {
        final id = await txn.insert('expenses', expense.toMap());
        await _saveShares(txn, id, expense);
        return id;
      });

  Future<int> updateExpense(Expense expense) async =>
      (await database).transaction((txn) async {
        final count = await txn.update(
          'expenses',
          expense.toMap(),
          where: 'id = ?',
          whereArgs: [expense.id],
        );
        await _saveShares(txn, expense.id!, expense);
        return count;
      });

  /// Replaces the people sharing an expense, with each person's exact part
  /// in paisa (and their percentage for a percentage split).
  static Future<void> _saveShares(
    Transaction txn,
    int expenseId,
    Expense expense,
  ) async {
    await txn.delete(
      'expense_shares',
      where: 'expenseId = ?',
      whereArgs: [expenseId],
    );
    if (!expense.isSplit) return;
    final parts = expenseShares(expense);
    for (final pid in expense.sharedWith.toSet()) {
      await txn.insert('expense_shares', {
        'expenseId': expenseId,
        'participantId': pid,
        'amount': parts[pid],
        'percent': expense.splitMethod == SplitMethod.percent
            ? expense.sharePercents[pid]
            : null,
      });
    }
  }

  Future<int> deleteExpense(int id) async => (await database).transaction((
    txn,
  ) async {
    await txn.delete('expense_shares', where: 'expenseId = ?', whereArgs: [id]);
    return txn.delete('expenses', where: 'id = ?', whereArgs: [id]);
  });

  /// Number of expenses where this person paid or shares the cost.
  Future<int> countExpensesUsing(int participantId) async {
    final result = await (await database).rawQuery(
      'SELECT COUNT(*) FROM expenses WHERE paidBy = ? OR id IN '
      '(SELECT expenseId FROM expense_shares WHERE participantId = ?)',
      [participantId, participantId],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<List<Participant>> getParticipants(int tripId) async =>
      (await (await database).query(
        'participants',
        where: 'tripId = ?',
        whereArgs: [tripId],
        orderBy: 'id',
      )).map(Participant.fromMap).toList();

  Future<int> addParticipant(Participant p) async =>
      (await database).insert('participants', p.toMap());

  Future<int> updateParticipant(Participant p) async => (await database).update(
    'participants',
    p.toMap(),
    where: 'id = ?',
    whereArgs: [p.id],
  );

  /// Removes a person. Refuses if any expense still uses them, because that
  /// would leave the expense pointing at someone who no longer exists.
  Future<int> deleteParticipant(int id) async {
    final used = await countExpensesUsing(id);
    if (used > 0) {
      throw StateError('This person is used in $used expense(s).');
    }
    return (await database).delete(
      'participants',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<PackingItem>> getPackingItems(int tripId) async =>
      (await (await database).query(
        'packing_items',
        where: 'tripId = ?',
        whereArgs: [tripId],
        orderBy: 'id',
      )).map(PackingItem.fromMap).toList();

  Future<int> addPackingItem(PackingItem item) async =>
      (await database).insert('packing_items', item.toMap());

  /// Adds several items at once; either all are saved or none are.
  Future<void> addPackingItems(List<PackingItem> items) async =>
      (await database).transaction((txn) async {
        for (final item in items) {
          await txn.insert('packing_items', item.toMap());
        }
      });

  Future<int> updatePackingItem(PackingItem item) async =>
      (await database).update(
        'packing_items',
        item.toMap(),
        where: 'id = ?',
        whereArgs: [item.id],
      );

  Future<int> deletePackingItem(int id) async => (await database).delete(
    'packing_items',
    where: 'id = ?',
    whereArgs: [id],
  );

  /// Unticks every item of a trip, e.g. to reuse the list for the way home.
  Future<int> unpackAll(int tripId) async => (await database).update(
    'packing_items',
    {'packed': 0},
    where: 'tripId = ?',
    whereArgs: [tripId],
  );

  /// A trip's bookings, dated ones first in date and time order.
  Future<List<Booking>> getBookings(int tripId) async {
    final list = (await (await database).query(
      'bookings',
      where: 'tripId = ?',
      whereArgs: [tripId],
      orderBy: 'id',
    )).map(Booking.fromMap).toList();
    return list..sort(compareBookings);
  }

  Future<int> addBooking(Booking b) async =>
      (await database).insert('bookings', b.toMap());

  Future<int> updateBooking(Booking b) async => (await database).update(
    'bookings',
    b.toMap(),
    where: 'id = ?',
    whereArgs: [b.id],
  );

  Future<int> deleteBooking(int id) async =>
      (await database).delete('bookings', where: 'id = ?', whereArgs: [id]);

  // ------------------------------------------------------------- search

  /// Turns search text into a LIKE pattern that matches it anywhere.
  /// %, _ and \ typed by the user are escaped, so they match literally
  /// instead of acting as wildcards. Use with "ESCAPE '\'".
  @visibleForTesting
  static String likePattern(String text) {
    final escaped = text
        .trim()
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
    return '%$escaped%';
  }

  static const _like = r"LIKE ? ESCAPE '\'";

  /// A trip's expenses matching the search text and every chosen filter,
  /// newest first. All values are passed as SQL parameters, never pasted
  /// into the SQL text. Text matching ignores upper/lower case.
  Future<List<Expense>> searchExpenses(
    int tripId,
    ExpenseFilter f, {
    DateTime? today,
  }) async {
    final db = await database;
    final where = <String>['e.tripId = ?'];
    final args = <Object?>[tripId];
    if (f.query.trim().isNotEmpty) {
      final q = likePattern(f.query);
      where.add(
        '(e.title $_like OR e.notes $_like OR e.category $_like '
        'OR e.paidBy IN (SELECT id FROM participants WHERE tripId = ? '
        'AND name $_like) '
        'OR e.id IN (SELECT s.expenseId FROM expense_shares s '
        'JOIN participants p ON p.id = s.participantId WHERE p.name $_like))',
      );
      args.addAll([q, q, q, tripId, q, q]);
    }
    if (f.category != null) {
      where.add('e.category = ?');
      args.add(f.category);
    }
    final range = presetRange(
      f.datePreset,
      today ?? DateTime.now(),
      from: f.from,
      to: f.to,
    );
    if (range != null) {
      where.add('e.date BETWEEN ? AND ?');
      args.addAll([range.from, range.to]);
    }
    if (f.minAmount != null) {
      where.add('e.amount >= ?');
      args.add(f.minAmount);
    }
    if (f.maxAmount != null) {
      where.add('e.amount <= ?');
      args.add(f.maxAmount);
    }
    if (f.paidBy != null) {
      where.add('e.paidBy = ?');
      args.add(f.paidBy);
    }
    if (f.splitMethod != null) {
      // Only split expenses have a meaningful split method.
      where.add('e.paidBy IS NOT NULL AND e.splitMethod = ?');
      args.add(f.splitMethod!.code);
    }
    final rows = await db.rawQuery(
      'SELECT e.* FROM expenses e WHERE ${where.join(' AND ')} '
      'ORDER BY e.date DESC, e.id DESC',
      args,
    );
    return _withShares(
      db,
      rows,
      'JOIN expenses e ON e.id = s.expenseId WHERE e.tripId = ?',
      [tripId],
    );
  }

  /// A trip's bookings matching the text, types and date range, in the
  /// usual date order. With a date range, undated bookings are left out.
  Future<List<Booking>> searchBookings(int tripId, BookingFilter f) async {
    final where = <String>['tripId = ?'];
    final args = <Object?>[tripId];
    if (f.query.trim().isNotEmpty) {
      final q = likePattern(f.query);
      where.add(
        '(title $_like OR reference $_like OR notes $_like OR type $_like)',
      );
      args.addAll([q, q, q, q]);
    }
    if (f.types.isNotEmpty) {
      where.add('type IN (${List.filled(f.types.length, '?').join(', ')})');
      args.addAll(f.types);
    }
    if (f.hasDates) {
      final r = rangeOf(f.from!, f.to!);
      where.add("date != '' AND date BETWEEN ? AND ?");
      args.addAll([r.from, r.to]);
    }
    final rows = await (await database).query(
      'bookings',
      where: where.join(' AND '),
      whereArgs: args,
    );
    return rows.map(Booking.fromMap).toList()..sort(compareBookings);
  }

  /// A trip's activities matching the text, date range and time filter,
  /// in calendar order. With a date range, unscheduled ones are left out.
  Future<List<ItineraryItem>> searchActivities(
    int tripId,
    ActivityFilter f,
  ) async {
    final where = <String>['tripId = ?'];
    final args = <Object?>[tripId];
    if (f.query.trim().isNotEmpty) {
      final q = likePattern(f.query);
      where.add('(title $_like OR location $_like OR notes $_like)');
      args.addAll([q, q, q]);
    }
    if (f.hasDates) {
      final r = rangeOf(f.from!, f.to!);
      where.add("date != '' AND date BETWEEN ? AND ?");
      args.addAll([r.from, r.to]);
    }
    switch (f.time) {
      case TimeFilter.timed:
        where.add("time != ''");
      case TimeFilter.untimed:
        where.add("time = ''");
      case TimeFilter.any:
        break;
    }
    final rows = await (await database).query(
      'itinerary',
      where: where.join(' AND '),
      whereArgs: args,
    );
    return rows.map(ItineraryItem.fromMap).toList()..sort(compareActivities);
  }

  // ------------------------------------------------------ backup/restore

  /// Every row of every table, for a backup.
  Future<Map<String, List<Map<String, Object?>>>> exportAllTables() async {
    final db = await database;
    const order = {
      'trips': 'id',
      'participants': 'id',
      'expenses': 'id',
      'expense_shares': 'expenseId, participantId',
      'itinerary': 'id',
      'packing_items': 'id',
      'bookings': 'id',
    };
    return {
      for (final MapEntry(key: table, value: by) in order.entries)
        table: [
          for (final row in await db.query(table, orderBy: by))
            Map<String, Object?>.of(row),
        ],
    };
  }

  /// Photo files used by trips now (cleaned up after a restore).
  Future<List<String>> allPhotoPaths() async => [
    for (final r in await (await database).query(
      'trips',
      columns: ['photoPath'],
      where: 'photoPath IS NOT NULL',
    ))
      r['photoPath'] as String,
  ];

  /// Replaces ALL data with [tables] (already checked by the backup code)
  /// in one transaction: either everything is restored or, if any insert
  /// fails, SQLite rolls back and the old data is untouched. Rows keep
  /// their ids, so every link between tables stays the same. A backup from
  /// an older database version gets the same fill-in steps as an upgrade.
  Future<void> replaceAllData(
    Map<String, List<Map<String, Object?>>> tables, {
    required int fromSchema,
  }) async => (await database).transaction((txn) async {
    const order = [
      'trips',
      'participants',
      'expenses',
      'expense_shares',
      'itinerary',
      'packing_items',
      'bookings',
    ];
    for (final table in order.reversed) {
      await txn.delete(table);
    }
    for (final table in order) {
      for (final row in tables[table] ?? const <Map<String, Object?>>[]) {
        await txn.insert(
          table,
          row,
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
    }
    if (fromSchema < 9) await fillEqualShareAmounts(txn);
    if (fromSchema < 10) await mapLegacyItineraryDates(txn);
  });
}
