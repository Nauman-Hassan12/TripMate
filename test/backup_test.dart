import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/models/expense.dart';
import 'package:tripmate/models/itinerary_item.dart';
import 'package:tripmate/models/packing_item.dart';
import 'package:tripmate/models/participant.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/models/booking.dart';
import 'package:tripmate/screens/settings_screen.dart';
import 'package:tripmate/utils/backup_service.dart';
import 'package:tripmate/utils/trip_helpers.dart';
import 'package:tripmate/utils/photo_store.dart';
import 'package:tripmate/utils/settlement.dart';

/// A real 1×1 PNG.
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

/// Builds a ZIP by hand, for damaged or unusual backups.
Uint8List zipOf(Map<String, List<int>> files) {
  final a = Archive();
  files.forEach(
    (name, bytes) => a.addFile(ArchiveFile(name, bytes.length, bytes)),
  );
  return Uint8List.fromList(ZipEncoder().encode(a));
}

/// backup.json content with every table, which tests then break on purpose.
Map<String, Object?> validJson() => {
  'app': 'TripMate',
  'formatVersion': 1,
  'schemaVersion': TripDatabase.schemaVersion,
  'createdAt': '2026-12-12T10:00:00.000',
  'tables': <String, Object?>{
    'trips': [
      {
        'id': 1,
        'name': 'Hunza',
        'destination': 'Hunza',
        'startDate': '2026-12-22',
        'endDate': '2026-12-26',
        'budget': 80000,
        'photoPath': null,
      },
    ],
    'participants': [
      {'id': 1, 'tripId': 1, 'name': 'Ali'},
    ],
    'expenses': [
      {
        'id': 1,
        'tripId': 1,
        'title': 'Tea',
        'amount': 100,
        'category': 'Food',
        'date': '2026-12-22',
        'notes': '',
        'paidBy': 1,
        'splitMethod': 'equal',
      },
    ],
    'expense_shares': [
      {'expenseId': 1, 'participantId': 1, 'amount': 10000, 'percent': null},
    ],
    'itinerary': <Object>[],
    'packing_items': <Object>[],
    'bookings': <Object>[],
  },
};

Uint8List zipJson(Object json, [Map<String, List<int>> extra = const {}]) =>
    zipOf({'backup.json': utf8.encode(jsonEncode(json)), ...extra});

String problem(Uint8List bytes) {
  try {
    checkBackup(bytes);
    return 'accepted';
  } on BackupException catch (e) {
    return e.message;
  }
}

void main() {
  late Directory dir;
  late Database db;
  late TripDatabase store;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('tripmate_backup');
    PhotoStore.folderForTesting = join(dir.path, 'trip_photos');
    LastBackupInfo.folderForTesting = dir.path;
    db = await TripDatabase.openAt(join(dir.path, 'app.db'));
    TripDatabase.useDatabaseForTesting(db);
    store = TripDatabase.instance;
  });

  tearDown(() async {
    await db.close();
    PhotoStore.folderForTesting = null;
    LastBackupInfo.folderForTesting = null;
    dir.deleteSync(recursive: true);
  });

  /// Two trips with photos, people, an unequal split, plan, packing and
  /// bookings. Returns the trip ids.
  Future<List<int>> addSampleData() async {
    final gallery = File(join(dir.path, 'IMG_1.png'))..writeAsBytesSync(png);
    final photo = await PhotoStore.keep(gallery.path);
    final hunza = await store.add(
      Trip(
        name: 'Hunza',
        destination: 'Hunza',
        startDate: '2026-12-22',
        endDate: '2026-12-26',
        budget: 80000,
        photoPath: photo,
      ),
    );
    final swat = await store.add(
      const Trip(
        name: 'Swat',
        destination: 'Kalam',
        startDate: '2027-05-01',
        endDate: '2027-05-03',
        budget: 30000,
      ),
    );
    final ali = await store.addParticipant(
      Participant(tripId: hunza, name: 'Ali'),
    );
    final sara = await store.addParticipant(
      Participant(tripId: hunza, name: 'Sara'),
    );
    await store.addExpense(
      Expense(
        tripId: hunza,
        title: 'Hotel',
        amount: 5000,
        category: 'Accommodation',
        date: '2026-12-22',
        paidBy: ali,
        sharedWith: [ali, sara],
        splitMethod: SplitMethod.amount,
        shareAmounts: {ali: 300000, sara: 200000},
      ),
    );
    await store.addExpense(
      Expense(
        tripId: hunza,
        title: 'Dinner',
        amount: 1000,
        category: 'Food',
        date: '2026-12-23',
        paidBy: sara,
        sharedWith: [ali, sara],
        splitMethod: SplitMethod.percent,
        sharePercents: {ali: 70, sara: 30},
      ),
    );
    await store.addExpense(
      Expense(
        tripId: swat,
        title: 'Fuel',
        amount: 9000,
        category: 'Transport',
        date: '2027-05-01',
      ),
    );
    await store.addItem(
      ItineraryItem(
        tripId: hunza,
        day: 'Day 2',
        date: '2026-12-23',
        time: '10:00',
        endTime: '12:00',
        title: 'Attabad Lake',
        notes: '',
        location: 'Gojal',
      ),
    );
    await store.addPackingItem(
      PackingItem(
        tripId: hunza,
        name: 'Jacket',
        category: 'Clothes',
        packed: true,
      ),
    );
    await store.addBooking(
      Booking(
        tripId: hunza,
        type: 'Hotel',
        title: 'Eagle Nest',
        reference: 'R-778',
      ),
    );
    return [hunza, swat];
  }

  /// All data without photo paths (which change on restore).
  Future<Map<String, Object?>> snapshot() async {
    final t = await store.exportAllTables();
    return {
      ...t,
      'trips': [
        for (final r in t['trips']!)
          {...r, 'photoPath': r['photoPath'] != null},
      ],
    };
  }

  group('create', () {
    test('packs every table and the photos, without phone paths', () async {
      await addSampleData();
      final b = await createBackup(store, now: DateTime(2026, 12, 12, 9));
      expect(b.fileName, 'TripMate_Backup_2026-12-12.zip');
      expect(b.summary.trips, 2);
      expect(b.summary.expenses, 3);
      expect(b.summary.people, 2);
      expect(b.summary.photos, 1);
      expect(b.missingPhotos, 0);

      final zip = ZipDecoder().decodeBytes(b.bytes);
      expect(zip.files.map((f) => f.name), contains('backup.json'));
      final json = jsonDecode(
        utf8.decode(zip.findFile('backup.json')!.content),
      ) as Map<String, Object?>;
      expect(json['app'], 'TripMate');
      expect(json['formatVersion'], 1);
      expect(json['schemaVersion'], TripDatabase.schemaVersion);
      final trips = (json['tables'] as Map)['trips'] as List;
      final ref = trips.first['photoPath'] as String;
      expect(ref, startsWith('photos/'));
      expect(
        utf8.decode(zip.findFile('backup.json')!.content),
        isNot(contains(dir.path.replaceAll(r'\', r'\\'))),
      );
      expect(zip.findFile(ref)!.content, png);
    });

    test('a deleted photo file is left out, not an error', () async {
      final ids = await addSampleData();
      final trip = (await store.getTrips()).firstWhere((t) => t.id == ids[0]);
      File(trip.photoPath!).deleteSync();
      final b = await createBackup(store);
      expect(b.missingPhotos, 1);
      expect(b.summary.photos, 0);
      expect(checkBackup(b.bytes).tables['trips']!.first['photoPath'], isNull);
    });
  });

  group('check', () {
    test('a valid backup passes', () {
      expect(problem(zipJson(validJson())), 'accepted');
    });

    test('rejects damaged, foreign and unsupported files', () {
      expect(
        problem(Uint8List.fromList(utf8.encode('hello'))),
        'This file is not a valid ZIP backup.',
      );
      expect(
        problem(
          zipOf({
            'notes.txt': [1, 2],
          }),
        ),
        contains('backup.json is missing'),
      );
      expect(
        problem(zipOf({'backup.json': utf8.encode('{ not json')})),
        contains('invalid JSON'),
      );
      expect(
        problem(zipJson({...validJson(), 'app': 'OtherApp'})),
        'This is not a TripMate backup.',
      );
      expect(
        problem(zipJson({...validJson(), 'formatVersion': 2})),
        contains('newer version of TripMate (format 2)'),
      );
      expect(
        problem(zipJson({...validJson(), 'schemaVersion': 99})),
        contains('database v99'),
      );
      expect(
        problem(zipJson({...validJson(), 'createdAt': 'yesterday'})),
        contains('creation date'),
      );
    });

    test('rejects missing sections, bad values and broken links', () {
      Map<String, Object?> edit(void Function(Map tables) change) {
        final j = validJson();
        change(j['tables'] as Map);
        return j;
      }

      expect(
        problem(zipJson(edit((t) => t.remove('bookings')))),
        contains('missing its "bookings"'),
      );
      expect(
        problem(zipJson(edit((t) => t['secrets'] = []))),
        contains('cannot read (secrets)'),
      );
      expect(
        problem(
          zipJson(edit((t) => (t['trips'] as List).first['budget'] = 'lots')),
        ),
        contains('invalid budget'),
      );
      expect(
        problem(zipJson(edit((t) => (t['trips'] as List).first['hacked'] = 1))),
        contains('hacked'),
      );
      expect(
        problem(
          zipJson(edit((t) => (t['participants'] as List).first['tripId'] = 7)),
        ),
        contains('belongs to a trip'),
      );
      expect(
        problem(
          zipJson(edit((t) => (t['expenses'] as List).first['paidBy'] = 9)),
        ),
        contains('unknown person'),
      );
      expect(
        problem(
          zipJson(
            edit(
              (t) => (t['expense_shares'] as List).add({
                'expenseId': 1,
                'participantId': 1,
                'amount': 0,
                'percent': null,
              }),
            ),
          ),
        ),
        contains('twice'),
      );
      expect(
        problem(
          zipJson(
            edit(
              (t) => (t['expenses'] as List).first['splitMethod'] = 'random',
            ),
          ),
        ),
        contains('split method'),
      );
    });

    test('checks photos: safe names, present, really pictures', () {
      Map<String, Object?> withPhoto(String ref) {
        final j = validJson();
        ((j['tables'] as Map)['trips'] as List).first['photoPath'] = ref;
        return j;
      }

      expect(
        problem(zipJson(withPhoto('photos/a.png'), {'photos/a.png': png})),
        'accepted',
      );
      expect(
        problem(zipJson(withPhoto('photos/a.png'))),
        contains('missing from the backup'),
      );
      expect(
        problem(
          zipJson(withPhoto('photos/a.png'), {
            'photos/a.png': [1, 2, 3],
          }),
        ),
        contains('not a picture'),
      );
      expect(
        problem(zipJson(withPhoto('../../evil.png'), {'../../evil.png': png})),
        contains('invalid photo name'),
      );
    });
  });

  group('restore', () {
    test('a backup with several trips restores exactly', () async {
      await addSampleData();
      final before = await snapshot();
      final oldPhoto = (await store.allPhotoPaths()).single;
      final backup = await createBackup(store);

      // Change everything after the backup was made.
      final extra = await store.add(
        const Trip(
          name: 'New',
          destination: 'X',
          startDate: '2027-01-01',
          endDate: '2027-01-01',
          budget: 1,
        ),
      );
      await store.delete(
        (await store.getTrips()).firstWhere((t) => t.name == 'Swat').id!,
      );
      expect(extra, greaterThan(0));

      await restoreBackup(store, checkBackup(backup.bytes));
      expect(await snapshot(), before);

      // The photo is back (new copy) and the old file was cleaned up.
      final restoredPhoto = (await store.allPhotoPaths()).single;
      expect(File(restoredPhoto).readAsBytesSync(), png);
      expect(File(oldPhoto).existsSync(), isFalse);

      // Links between tables still work: same balances as before.
      final hunza = (await store.getTrips()).firstWhere(
        (t) => t.name == 'Hunza',
      );
      final balances = computeBalances(
        await store.getParticipants(hunza.id!),
        await store.getExpenses(hunza.id!),
      );
      expect(
        {for (final b in balances) b.person.name: b.net},
        {'Ali': 500000 - 300000 - 70000, 'Sara': 100000 - 200000 - 30000},
      );
    });

    test('an empty backup empties the app', () async {
      final empty = await createBackup(store);
      await addSampleData();
      await restoreBackup(store, checkBackup(empty.bytes));
      expect(await store.getTrips(), isEmpty);
      final t = await store.exportAllTables();
      expect(t.values.every((rows) => rows.isEmpty), isTrue);
    });

    test(
      'a failure part-way keeps the old data and removes new photos',
      () async {
        await addSampleData();
        final before = await snapshot();
        final good = checkBackup(
          zipJson(
            {
              ...validJson(),
              'tables': {
                ...(validJson()['tables'] as Map<String, Object?>),
                'trips': [
                  {
                    ...((validJson()['tables'] as Map)['trips'] as List).first
                        as Map<String, Object?>,
                    'photoPath': 'photos/p.png',
                  },
                ],
              },
            },
            {'photos/p.png': png},
          ),
        );
        // Bypass the checks to force SQLite to fail half way through:
        // the same share twice breaks the primary key.
        final broken = CheckedBackup(good.summary, {
          ...good.tables,
          'expense_shares': [
            ...good.tables['expense_shares']!,
            ...good.tables['expense_shares']!,
          ],
        }, good.photos);

        await expectLater(
          restoreBackup(store, broken),
          throwsA(
            isA<BackupException>().having(
              (e) => e.message,
              'message',
              contains('nothing was changed'),
            ),
          ),
        );
        expect(await snapshot(), before);
        final photos = Directory(PhotoStore.folderForTesting!)
            .listSync()
            .map((f) => basename(f.path));
        expect(photos.where((n) => n.startsWith('trip_restored_')), isEmpty);
      },
    );

    test(
      'if data changed outside the transaction, the safety copy is put back',
      () async {
        await addSampleData();
        final before = await snapshot();
        final good = checkBackup(zipJson(validJson()));
        // A failure the transaction cannot undo: rows are deleted directly,
        // then the restore step throws.
        await expectLater(
          restoreBackup(
            store,
            good,
            replaceForTesting: (_, _) async {
              final raw = await store.database;
              await raw.delete('expense_shares');
              await raw.delete('expenses');
              throw StateError('disk full');
            },
          ),
          throwsA(
            isA<BackupException>().having(
              (e) => e.message,
              'message',
              allOf(contains('nothing was changed'), contains('disk full')),
            ),
          ),
        );
        expect(await snapshot(), before);
      },
    );

    test('a photo that cannot be written stops the restore cleanly', () async {
      await addSampleData();
      final before = await snapshot();
      final j = validJson();
      final trips = (j['tables'] as Map)['trips'] as List;
      trips[0] = {
        ...trips[0] as Map<String, Object?>,
        'photoPath': 'photos/p.png',
      };
      final good = checkBackup(zipJson(j, {'photos/p.png': png}));
      // Make the photo folder unusable: replace it with a plain file.
      final folder = Directory(PhotoStore.folderForTesting!);
      if (folder.existsSync()) folder.deleteSync(recursive: true);
      File(folder.path).writeAsStringSync('not a folder');
      addTearDown(() {
        final f = File(folder.path);
        if (f.existsSync()) f.deleteSync();
      });
      await expectLater(
        restoreBackup(store, good),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message,
            'message',
            contains('nothing was changed'),
          ),
        ),
      );
      expect(await snapshot(), before);
    });

    test('a backup from an older database version is upgraded', () async {
      final j = validJson();
      j['schemaVersion'] = 8;
      final t = j['tables'] as Map;
      // v8 had no split amounts and no itinerary dates.
      t['expenses'] = [
        {
          'id': 1,
          'tripId': 1,
          'title': 'Tea',
          'amount': 100,
          'category': 'Food',
          'date': '2026-12-22',
          'notes': '',
          'paidBy': 1,
        },
      ];
      t['expense_shares'] = [
        {'expenseId': 1, 'participantId': 1},
      ];
      t['itinerary'] = [
        {
          'id': 1,
          'tripId': 1,
          'day': 'Day 3',
          'time': '',
          'title': 'Fort',
          'notes': '',
        },
      ];
      await restoreBackup(store, checkBackup(zipJson(j)));
      final e = (await store.getExpenses(1)).single;
      expect(e.splitMethod, SplitMethod.equal);
      expect(e.shareAmounts, {1: 10000});
      expect((await store.getItems(1)).single.date, '2026-12-24');
    });
  });

  test('counts read naturally: "1 trip", "2 trips", "1 person"', () {
    expect(plural(1, 'trip'), '1 trip');
    expect(plural(2, 'trip'), '2 trips');
    expect(plural(0, 'photo'), '0 photos');
    expect(plural(1, 'person', 'people'), '1 person');
    expect(plural(3, 'activity', 'activities'), '3 activities');
  });

  group('last backup info', () {
    test('saved and read back; a damaged file means none', () async {
      expect(await LastBackupInfo.read(), isNull);
      await LastBackupInfo(
        date: DateTime(2026, 12, 12, 9, 30),
        fileName: 'TripMate_Backup_2026-12-12.zip',
        sizeBytes: 2048,
        trips: 2,
        expenses: 3,
      ).save();
      final info = await LastBackupInfo.read();
      expect(info!.fileName, 'TripMate_Backup_2026-12-12.zip');
      expect(info.trips, 2);
      File(join(dir.path, 'last_backup.json')).writeAsStringSync('{oops');
      expect(await LastBackupInfo.read(), isNull);
    });
  });

  group('settings screen', () {
    /// Real file and database work runs outside the fake clock, so keep
    /// giving it real time until the busy bar is gone (and [until], if
    /// given, has appeared), then let animations finish.
    Future<void> settle(WidgetTester tester, [Finder? until]) async {
      bool waiting() =>
          find.byType(LinearProgressIndicator).evaluate().isNotEmpty ||
          (until != null && until.evaluate().isEmpty);
      for (var i = 0; i < 6 || (i < 80 && waiting()); i++) {
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
    }

    testWidgets('create, share, then restore with a warning', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(addSampleData);
      final actions = _FakeActions();
      await tester.pumpWidget(
        MaterialApp(home: SettingsScreen(actions: actions)),
      );
      await settle(tester);
      expect(find.text('Data management'), findsOneWidget);
      expect(find.text('No backup created yet.'), findsOneWidget);

      await tester.tap(find.text('Create backup'));
      await settle(tester, find.text('Backup ready'));
      expect(find.text('Backup ready'), findsOneWidget);
      await tester.tap(find.text('Share'));
      await settle(tester, find.text('Backup shared'));
      expect(actions.shared, isNotNull);
      expect(find.text('Backup shared'), findsOneWidget);
      expect(find.textContaining('2 trips · 3 expenses'), findsOneWidget);

      // A file that is not a backup is refused with a reason.
      actions.toPick = Uint8List.fromList([1, 2, 3]);
      await tester.tap(find.text('Restore backup'));
      await settle(tester);
      expect(find.text('Cannot restore this backup'), findsOneWidget);
      expect(find.text('This file is not a valid ZIP backup.'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await settle(tester);

      // The real backup: warning first; Cancel changes nothing.
      await tester.runAsync(
        () async => store.delete((await store.getTrips()).first.id!),
      );
      actions.toPick = actions.shared!.bytes;
      await tester.tap(find.text('Restore backup'));
      await settle(tester);
      expect(
        find.textContaining('Restoring this backup may replace your existing'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect((await tester.runAsync(store.getTrips))!, hasLength(1));

      await tester.tap(find.text('Restore backup'));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Restore'));
      await settle(tester, find.text('Backup restored'));
      expect(find.text('Backup restored'), findsOneWidget);
      expect((await tester.runAsync(store.getTrips))!, hasLength(2));
    });
  });
}

class _FakeActions extends BackupActions {
  CreatedBackup? shared;
  Uint8List? toPick;

  @override
  Future<bool> share(CreatedBackup b) async {
    shared = b;
    return true;
  }

  @override
  Future<bool> save(CreatedBackup b) async => true;

  @override
  Future<Uint8List?> pickBackup() async => toPick;
}
