import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../database/trip_database.dart';
import 'photo_store.dart';

/// Backup and restore of all TripMate data as one ZIP file:
///
///   TripMate_Backup_2026-12-12.zip
///     backup.json      app id, format version, schema version, date,
///                      counts and every row of every table
///     photos/...       the trip cover photos
///
/// The backup format version is separate from the database version: the
/// database can gain columns without changing how backups are packed.

const backupAppId = 'TripMate';
const backupFormatVersion = 1;

/// A problem with a chosen backup file, explained for the user.
class BackupException implements Exception {
  final String message;
  const BackupException(this.message);
  @override
  String toString() => message;
}

/// What a backup holds, shown before restoring and after creating.
class BackupSummary {
  final DateTime createdAt;
  final int schemaVersion;
  final int trips, expenses, people, activities, bookings, packingItems;
  final int photos;

  const BackupSummary({
    required this.createdAt,
    required this.schemaVersion,
    required this.trips,
    required this.expenses,
    required this.people,
    required this.activities,
    required this.bookings,
    required this.packingItems,
    required this.photos,
  });

  factory BackupSummary.of(
    Map<String, List<Map<String, Object?>>> tables,
    int photos,
    DateTime createdAt,
    int schemaVersion,
  ) => BackupSummary(
    createdAt: createdAt,
    schemaVersion: schemaVersion,
    trips: tables['trips']!.length,
    expenses: tables['expenses']!.length,
    people: tables['participants']!.length,
    activities: tables['itinerary']!.length,
    bookings: tables['bookings']!.length,
    packingItems: tables['packing_items']!.length,
    photos: photos,
  );
}

/// A created backup: the ZIP bytes and what is in them.
class CreatedBackup {
  final Uint8List bytes;
  final String fileName;
  final BackupSummary summary;

  /// Trips whose photo file had gone missing; they get the landscape.
  final int missingPhotos;

  const CreatedBackup(
    this.bytes,
    this.fileName,
    this.summary,
    this.missingPhotos,
  );
}

/// A backup that passed every check and is ready to restore.
class CheckedBackup {
  final BackupSummary summary;
  final Map<String, List<Map<String, Object?>>> tables;

  /// "photos/x.jpg" -> bytes.
  final Map<String, Uint8List> photos;

  const CheckedBackup(this.summary, this.tables, this.photos);
}

// ------------------------------------------------------------ table rules

/// A column's type in a backup: text, whole number or any number,
/// and whether it may be empty (null).
enum _Type { text, integer, number }

class _Col {
  final _Type type;
  final bool nullable;

  /// Value used when an older backup has no such column.
  final Object? fallback;
  final bool required;

  const _Col(
    this.type, {
    this.nullable = false,
    this.fallback,
    this.required = true,
  });
}

const _id = _Col(_Type.integer);
const _text = _Col(_Type.text);

/// Every table and column a format-1 backup may contain. Columns added in
/// later database versions are optional so older backups still restore.
const _schema = <String, Map<String, _Col>>{
  'trips': {
    'id': _id,
    'name': _text,
    'destination': _text,
    'startDate': _text,
    'endDate': _text,
    'budget': _Col(_Type.number),
    'photoPath': _Col(_Type.text, nullable: true, required: false),
  },
  'participants': {'id': _id, 'tripId': _id, 'name': _text},
  'expenses': {
    'id': _id,
    'tripId': _id,
    'title': _text,
    'amount': _Col(_Type.number),
    'category': _text,
    'date': _text,
    'notes': _Col(_Type.text, fallback: '', required: false),
    'paidBy': _Col(_Type.integer, nullable: true, required: false),
    'splitMethod': _Col(_Type.text, fallback: 'equal', required: false),
  },
  'expense_shares': {
    'expenseId': _id,
    'participantId': _id,
    'amount': _Col(_Type.integer, nullable: true, required: false),
    'percent': _Col(_Type.number, nullable: true, required: false),
  },
  'itinerary': {
    'id': _id,
    'tripId': _id,
    'day': _text,
    'time': _text,
    'title': _text,
    'notes': _text,
    'date': _Col(_Type.text, fallback: '', required: false),
    'endTime': _Col(_Type.text, fallback: '', required: false),
    'location': _Col(_Type.text, fallback: '', required: false),
  },
  'packing_items': {
    'id': _id,
    'tripId': _id,
    'name': _text,
    'category': _text,
    'packed': _Col(_Type.integer),
  },
  'bookings': {
    'id': _id,
    'tripId': _id,
    'type': _text,
    'title': _text,
    'reference': _text,
    'date': _text,
    'time': _text,
    'notes': _text,
  },
};

/// Tables in the order they are restored (parents before children).
const backupTables = [
  'trips',
  'participants',
  'expenses',
  'expense_shares',
  'itinerary',
  'packing_items',
  'bookings',
];

final _photoName = RegExp(r'^photos/[A-Za-z0-9_.-]{1,100}$');

/// "TripMate_Backup_2026-12-12.zip".
String backupFileName(DateTime when) =>
    'TripMate_Backup_${DateFormat('yyyy-MM-dd').format(when)}.zip';

/// True if [bytes] start like a JPEG, PNG, WebP, GIF or HEIC picture.
bool looksLikeImage(Uint8List b) {
  bool at(int i, List<int> sig) =>
      b.length >= i + sig.length &&
      listEquals(b.sublist(i, i + sig.length), sig);
  return at(0, [0xFF, 0xD8, 0xFF]) ||
      at(0, [0x89, 0x50, 0x4E, 0x47]) ||
      (at(0, ascii.encode('RIFF')) && at(8, ascii.encode('WEBP'))) ||
      at(0, ascii.encode('GIF8')) ||
      at(4, ascii.encode('ftyp'));
}

// ---------------------------------------------------------------- create

/// Packs every table and the cover photos into a ZIP.
/// Photo files that no longer exist are left out and their trip simply
/// shows the painted landscape after restoring.
Future<CreatedBackup> createBackup(TripDatabase db, {DateTime? now}) async {
  final created = now ?? DateTime.now();
  final tables = await db.exportAllTables();
  final archive = Archive();
  final added = <String, String>{}; // original path -> name in the ZIP
  var missing = 0;

  final trips = <Map<String, Object?>>[];
  for (final trip in tables['trips']!) {
    final row = Map<String, Object?>.of(trip);
    final path = row['photoPath'] as String?;
    if (path != null) {
      var name = added[path];
      if (name == null) {
        final file = File(path);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          // Unique, safe name inside the ZIP (never the phone's folders).
          name =
              'photos/trip_${row['id']}_${added.length}'
              '${p.extension(path).toLowerCase().replaceAll(RegExp(r'[^a-z0-9.]'), '')}';
          archive.addFile(ArchiveFile(name, bytes.length, bytes));
          added[path] = name;
        }
      }
      if (name == null) missing++;
      row['photoPath'] = name;
    }
    trips.add(row);
  }
  tables['trips'] = trips;

  final summary = BackupSummary.of(
    tables,
    added.length,
    created,
    TripDatabase.schemaVersion,
  );
  final json = utf8.encode(
    jsonEncode({
      'app': backupAppId,
      'formatVersion': backupFormatVersion,
      'schemaVersion': TripDatabase.schemaVersion,
      'createdAt': created.toIso8601String(),
      'counts': {
        'trips': summary.trips,
        'expenses': summary.expenses,
        'participants': summary.people,
        'activities': summary.activities,
        'bookings': summary.bookings,
        'packingItems': summary.packingItems,
        'photos': summary.photos,
      },
      'tables': tables,
    }),
  );
  archive.addFile(ArchiveFile('backup.json', json.length, json));
  final zip = Uint8List.fromList(ZipEncoder().encode(archive));
  return CreatedBackup(zip, backupFileName(created), summary, missing);
}

// ----------------------------------------------------------------- check

/// Reads a chosen file and checks everything before anything is changed:
/// that it is a ZIP, made by TripMate, in a supported format and database
/// version, with every table present, every value of the right type, no
/// duplicate ids, every link (trip, person, expense) pointing at a row that
/// exists, and every photo present and really a picture.
/// Throws [BackupException] with a clear message otherwise.
CheckedBackup checkBackup(Uint8List zipBytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(zipBytes, verify: true);
  } catch (_) {
    throw const BackupException('This file is not a valid ZIP backup.');
  }
  final jsonFile = archive.findFile('backup.json');
  if (jsonFile == null) {
    throw const BackupException(
      'This is not a TripMate backup (backup.json is missing).',
    );
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(jsonFile.content as List<int>));
  } catch (_) {
    throw const BackupException('The backup data is damaged (invalid JSON).');
  }
  if (decoded is! Map<String, Object?> || decoded['app'] != backupAppId) {
    throw const BackupException('This is not a TripMate backup.');
  }
  final format = decoded['formatVersion'];
  if (format is! int || format < 1) {
    throw const BackupException('The backup format is not recognised.');
  }
  if (format > backupFormatVersion) {
    throw BackupException(
      'This backup was made by a newer version of TripMate (format $format). '
      'Update the app to restore it.',
    );
  }
  final schema = decoded['schemaVersion'];
  if (schema is! int || schema < 1) {
    throw const BackupException('The backup has no valid database version.');
  }
  if (schema > TripDatabase.schemaVersion) {
    throw BackupException(
      'This backup was made by a newer version of TripMate (database v$schema). '
      'Update the app to restore it.',
    );
  }
  final created = DateTime.tryParse('${decoded['createdAt']}');
  if (created == null) {
    throw const BackupException('The backup has no valid creation date.');
  }
  final rawTables = decoded['tables'];
  if (rawTables is! Map<String, Object?>) {
    throw const BackupException('The backup has no data section.');
  }
  final unknownTables = rawTables.keys.where((t) => !_schema.containsKey(t));
  if (unknownTables.isNotEmpty) {
    throw BackupException(
      'The backup contains data this version cannot read '
      '(${unknownTables.join(', ')}).',
    );
  }

  final tables = <String, List<Map<String, Object?>>>{};
  for (final table in backupTables) {
    final rows = rawTables[table];
    if (rows is! List) {
      throw BackupException('The backup is missing its "$table" data.');
    }
    tables[table] = [
      for (final (i, row) in rows.indexed) _checkRow(table, i, row),
    ];
  }
  _checkLinks(tables);

  // Photos: every reference must be a safe name with a real picture.
  final photos = <String, Uint8List>{};
  for (final trip in tables['trips']!) {
    final ref = trip['photoPath'] as String?;
    if (ref == null || photos.containsKey(ref)) continue;
    if (!_photoName.hasMatch(ref)) {
      throw BackupException(
        'Trip "${trip['name']}" has an invalid photo name.',
      );
    }
    final file = archive.findFile(ref);
    if (file == null) {
      throw BackupException(
        'The photo for trip "${trip['name']}" is missing from the backup.',
      );
    }
    final bytes = Uint8List.fromList(file.content as List<int>);
    if (!looksLikeImage(bytes)) {
      throw BackupException(
        'The photo for trip "${trip['name']}" is damaged or not a picture.',
      );
    }
    photos[ref] = bytes;
  }

  return CheckedBackup(
    BackupSummary.of(tables, photos.length, created, schema),
    tables,
    photos,
  );
}

Map<String, Object?> _checkRow(String table, int index, Object? raw) {
  String where() => '"$table" row ${index + 1}';
  if (raw is! Map<String, Object?>) {
    throw BackupException('The backup is damaged: ${where()} is not valid.');
  }
  final columns = _schema[table]!;
  final unknown = raw.keys.where((c) => !columns.containsKey(c));
  if (unknown.isNotEmpty) {
    throw BackupException(
      'The backup contains data this version cannot read '
      '(${unknown.join(', ')} in "$table").',
    );
  }
  final row = <String, Object?>{};
  for (final MapEntry(key: name, value: col) in columns.entries) {
    if (!raw.containsKey(name)) {
      if (col.required) {
        throw BackupException(
          'The backup is damaged: ${where()} has no $name.',
        );
      }
      row[name] = col.fallback;
      continue;
    }
    final v = raw[name];
    final ok = switch ((v, col.type)) {
      (null, _) => col.nullable,
      (String _, _Type.text) => true,
      (int _, _Type.integer) => true,
      (num n, _Type.number) => n.isFinite,
      _ => false,
    };
    if (!ok) {
      throw BackupException(
        'The backup is damaged: ${where()} has an invalid $name.',
      );
    }
    row[name] = v;
  }
  if (table == 'expenses' &&
      !const ['equal', 'amount', 'percent'].contains(row['splitMethod'])) {
    throw BackupException('The backup is damaged: ${where()} split method.');
  }
  if (table == 'packing_items' && row['packed'] != 0 && row['packed'] != 1) {
    throw BackupException('The backup is damaged: ${where()} packed value.');
  }
  if (table == 'expense_shares' && (row['amount'] as int? ?? 0) < 0) {
    throw BackupException('The backup is damaged: ${where()} negative share.');
  }
  return row;
}

/// No duplicate ids, and every link points at a row of the same trip.
void _checkLinks(Map<String, List<Map<String, Object?>>> t) {
  Map<int, int> idsOf(String table) {
    final ids = <int, int>{}; // id -> tripId
    for (final r in t[table]!) {
      final id = r['id'] as int;
      if (ids.containsKey(id)) {
        throw BackupException('The backup is damaged: "$table" id $id twice.');
      }
      ids[id] = table == 'trips' ? id : r['tripId'] as int;
    }
    return ids;
  }

  final trips = idsOf('trips');
  final people = idsOf('participants');
  final expenses = idsOf('expenses');
  for (final table in [
    'participants',
    'expenses',
    'itinerary',
    'packing_items',
    'bookings',
  ]) {
    if (table != 'participants' && table != 'expenses') idsOf(table);
    for (final r in t[table]!) {
      if (!trips.containsKey(r['tripId'])) {
        throw BackupException(
          'The backup is damaged: "$table" row ${r['id']} belongs to a trip '
          'that is not in the backup.',
        );
      }
    }
  }
  for (final e in t['expenses']!) {
    final payer = e['paidBy'] as int?;
    if (payer != null && people[payer] != e['tripId']) {
      throw BackupException(
        'The backup is damaged: expense ${e['id']} is paid by an unknown person.',
      );
    }
  }
  final pairs = <String>{};
  for (final s in t['expense_shares']!) {
    final e = s['expenseId'] as int, pid = s['participantId'] as int;
    if (!expenses.containsKey(e) || people[pid] != expenses[e]) {
      throw BackupException(
        'The backup is damaged: a share links expense $e and person $pid, '
        'which do not belong together.',
      );
    }
    if (!pairs.add('$e/$pid')) {
      throw BackupException('The backup is damaged: a share appears twice.');
    }
  }
}

// --------------------------------------------------------------- restore

/// Replaces all TripMate data with a checked backup.
///
/// 0. A temporary safety copy of the current data is kept in memory.
/// 1. The backup's photos are written to the app's photo folder first,
///    under new names.
/// 2. Every table is emptied and refilled inside ONE database transaction.
///    If anything fails, SQLite rolls the whole transaction back, so the
///    previous data is still there exactly as it was, and the new photo
///    files are deleted again. The data is then compared with the safety
///    copy and, if anything differs, the copy is put back.
/// 3. Only after success are the old trips' photo files removed.
Future<void> restoreBackup(
  TripDatabase db,
  CheckedBackup backup, {
  @visibleForTesting
  Future<void> Function(
    Map<String, List<Map<String, Object?>>> tables,
    int fromSchema,
  )?
  replaceForTesting,
}) async {
  final replace =
      replaceForTesting ??
      (tables, fromSchema) => db.replaceAllData(tables, fromSchema: fromSchema);
  final oldPhotos = await db.allPhotoPaths();
  // A temporary safety copy of the current data, taken before anything
  // changes. SQLite's transaction already undoes a failed restore; this
  // copy is a second line of defence, used only if the data afterwards
  // does not match it.
  final safety = await db.exportAllTables();
  final written = <String>[];
  final newPath = <String, String>{};
  try {
    final folder = await PhotoStore.folderPath();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    for (final (i, MapEntry(key: ref, value: bytes))
        in backup.photos.entries.indexed) {
      final path = p.join(
        folder,
        'trip_restored_${stamp}_$i${p.extension(ref)}',
      );
      written.add(path);
      newPath[ref] = path;
      await File(path).writeAsBytes(bytes, flush: true);
    }
    final tables = {
      ...backup.tables,
      'trips': [
        for (final t in backup.tables['trips']!)
          {...t, 'photoPath': newPath[t['photoPath']]},
      ],
    };
    await replace(tables, backup.summary.schemaVersion);
  } catch (e) {
    for (final path in written) {
      await PhotoStore.remove(path);
    }
    final recovered = await _recover(db, safety);
    throw BackupException(
      recovered
          ? 'Restoring failed, so nothing was changed. Your previous data is '
                'still there. ($e)'
          : 'Restoring failed and the previous data could not be put back. '
                'Restore your most recent backup again. ($e)',
    );
  }
  for (final old in oldPhotos) {
    if (!written.contains(old)) await PhotoStore.remove(old);
  }
}

/// Makes sure the data matches [safety] after a failed restore, putting
/// the safety copy back if it does not. True when the data is as before.
Future<bool> _recover(
  TripDatabase db,
  Map<String, List<Map<String, Object?>>> safety,
) async {
  try {
    final now = await db.exportAllTables();
    if (jsonEncode(now) == jsonEncode(safety)) return true;
    await db.replaceAllData(safety, fromSchema: TripDatabase.schemaVersion);
    return jsonEncode(await db.exportAllTables()) == jsonEncode(safety);
  } catch (_) {
    return false;
  }
}

// ----------------------------------------------------- last backup info

/// Details of the most recent backup, kept in a small JSON file next to
/// the database (not in the database, so a restore does not overwrite it).
class LastBackupInfo {
  final DateTime date;
  final String fileName;
  final int sizeBytes;
  final int trips, expenses;

  const LastBackupInfo({
    required this.date,
    required this.fileName,
    required this.sizeBytes,
    required this.trips,
    required this.expenses,
  });

  Map<String, Object?> toJson() => {
    'date': date.toIso8601String(),
    'fileName': fileName,
    'sizeBytes': sizeBytes,
    'trips': trips,
    'expenses': expenses,
  };

  static LastBackupInfo? fromJson(Object? j) {
    if (j is! Map<String, Object?>) return null;
    final date = DateTime.tryParse('${j['date']}');
    if (date == null ||
        j['fileName'] is! String ||
        j['sizeBytes'] is! int ||
        j['trips'] is! int ||
        j['expenses'] is! int) {
      return null;
    }
    return LastBackupInfo(
      date: date,
      fileName: j['fileName'] as String,
      sizeBytes: j['sizeBytes'] as int,
      trips: j['trips'] as int,
      expenses: j['expenses'] as int,
    );
  }

  /// Lets tests use a temporary folder.
  @visibleForTesting
  static String? folderForTesting;

  static Future<File> _file() async => File(
    p.join(folderForTesting ?? await getDatabasesPath(), 'last_backup.json'),
  );

  /// Null when no backup was made yet (or the file is unreadable).
  static Future<LastBackupInfo?> read() async {
    try {
      final f = await _file();
      if (!await f.exists()) return null;
      return fromJson(jsonDecode(await f.readAsString()));
    } catch (_) {
      return null;
    }
  }

  Future<void> save() async =>
      (await _file()).writeAsString(jsonEncode(toJson()), flush: true);
}
