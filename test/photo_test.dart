import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/main.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/screens/trip_form_dialog.dart';
import 'package:tripmate/utils/photo_store.dart';
import 'package:tripmate/widgets/landscape_scene.dart';
import 'package:tripmate/widgets/trip_scene.dart';

/// A real 1×1 PNG, so Image.file can decode it.
final pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

const trip = Trip(
  id: 1,
  name: 'Hunza',
  destination: 'Karimabad',
  startDate: '2026-12-10',
  endDate: '2026-12-14',
  budget: 50000,
);

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late Directory dir;
  late String photos;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    dir = Directory.systemTemp.createTempSync('tripmate_photo');
    photos = join(dir.path, 'trip_photos');
    PhotoStore.folderForTesting = photos;
  });
  tearDown(() {
    PhotoStore.folderForTesting = null;
    dir.deleteSync(recursive: true);
  });

  /// A picked photo in the "gallery" (outside the app's photo folder).
  String galleryPhoto([String name = 'IMG_001.png']) {
    final f = File(join(dir.path, name))..writeAsBytesSync(pngBytes);
    return f.path;
  }

  test('v7 database upgrades to v8: trips get photoPath = NULL', () async {
    final path = join(dir.path, 'v7.db');
    final old = await openDatabase(
      path,
      version: 7,
      onCreate: (db, _) => db.execute(
        'CREATE TABLE trips (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'name TEXT NOT NULL, destination TEXT NOT NULL, '
        'startDate TEXT NOT NULL, endDate TEXT NOT NULL, budget REAL NOT NULL)',
      ),
    );
    await old.insert('trips', {
      'name': 'Old',
      'destination': 'Swat',
      'startDate': '2026-07-01',
      'endDate': '2026-07-03',
      'budget': 1,
    });
    await old.close();

    final db = await TripDatabase.openAt(path);
    final row = (await db.query('trips')).single;
    expect(row['name'], 'Old');
    expect(row.containsKey('photoPath'), isTrue);
    expect(row['photoPath'], isNull);
    await db.close();
  });

  test('photoPath is saved and loaded; withPhoto changes only the photo', () {
    final withPic = trip.withPhoto('/a/b.jpg');
    expect(Trip.fromMap(withPic.toMap()).photoPath, '/a/b.jpg');
    expect(
      withPic.toMap()..remove('photoPath'),
      trip.toMap()..remove('photoPath'),
    );
    expect(withPic.withPhoto(null).photoPath, isNull);
  });

  group('PhotoStore', () {
    test('keeps a copy in the app folder; the original is untouched', () async {
      final original = galleryPhoto();
      final kept = await PhotoStore.keep(original);
      expect(isWithin(photos, kept), isTrue);
      expect(extension(kept), '.png');
      expect(File(kept).readAsBytesSync(), pngBytes);
      expect(File(original).existsSync(), isTrue);
      // Keeping a photo that is already in the folder does not copy it again.
      expect(await PhotoStore.keep(kept), kept);
    });

    test('removes only its own photos', () async {
      final original = galleryPhoto();
      final kept = await PhotoStore.keep(original);
      await PhotoStore.remove(original); // outside the folder: ignored
      expect(File(original).existsSync(), isTrue);
      await PhotoStore.remove(kept);
      expect(File(kept).existsSync(), isFalse);
      await PhotoStore.remove(kept); // already gone: no error
      await PhotoStore.remove(null);
    });
  });

  group('Trip picture', () {
    testWidgets('shows the photo when it exists', (tester) async {
      final path = galleryPhoto();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: TripScene(trip: trip.withPhoto(path)),
        ),
      );
      await settle(tester);
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(LandscapeScene), findsNothing);
    });

    testWidgets('falls back to the landscape if the photo is missing', (
      tester,
    ) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: TripScene(trip: trip.withPhoto(join(dir.path, 'gone.jpg'))),
        ),
      );
      await settle(tester);
      expect(find.byType(LandscapeScene), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Trip form cover picture', () {
    Future<List<Object?>> openForm(WidgetTester tester, Widget form) async {
      final results = <Object?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async => results.add(
                await showDialog<Object>(
                  context: context,
                  builder: (_) => form,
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

    testWidgets('choose a photo, then save it with the trip', (tester) async {
      final path = galleryPhoto();
      final results = await openForm(
        tester,
        TripFormDialog(trip: trip, pickPhoto: () async => path),
      );
      expect(find.text('Choose photo'), findsOneWidget);
      expect(find.text('Use landscape'), findsNothing);

      await tester.ensureVisible(find.text('Choose photo'));
      await tester.pump();
      await tester.tap(find.text('Choose photo'));
      await settle(tester);
      expect(find.text('Change photo'), findsOneWidget);
      expect(find.text('Use landscape'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((results.single as Trip).photoPath, path);
    });

    testWidgets('a cancelled pick changes nothing; "Use landscape" removes', (
      tester,
    ) async {
      final results = await openForm(
        tester,
        TripFormDialog(
          trip: trip.withPhoto(galleryPhoto()),
          pickPhoto: () async => null, // user closed the gallery
        ),
      );
      await tester.ensureVisible(find.text('Change photo'));
      await tester.pump();
      await tester.tap(find.text('Change photo'));
      await settle(tester);
      expect(find.text('Change photo'), findsOneWidget);

      await tester.ensureVisible(find.text('Use landscape'));
      await tester.pump();
      await tester.tap(find.text('Use landscape'));
      await tester.pump();
      expect(find.text('Choose photo'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((results.single as Trip).photoPath, isNull);
    });

    testWidgets('a gallery error shows a message instead of crashing', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripFormDialog(
              pickPhoto: () async => throw Exception('no gallery'),
            ),
          ),
        ),
      );
      await tester.ensureVisible(find.text('Choose photo'));
      await tester.pump();
      await tester.tap(find.text('Choose photo'));
      await tester.pump();
      expect(find.textContaining('Could not open the gallery'), findsOneWidget);
    });
  });

  testWidgets('deleting a trip deletes its kept photo', (tester) async {
    final db = (await tester.runAsync(
      () => TripDatabase.openAt(join(dir.path, 'app.db')),
    ))!;
    TripDatabase.useDatabaseForTesting(db);
    final kept = (await tester.runAsync(
      () => PhotoStore.keep(galleryPhoto()),
    ))!;
    await tester.runAsync(
      () => TripDatabase.instance.add(
        const Trip(
          name: 'Photo trip',
          destination: 'Naran',
          startDate: '2026-12-20',
          endDate: '2026-12-22',
          budget: 1000,
        ).withPhoto(kept),
      ),
    );
    await tester.pumpWidget(const TripMate());
    await settle(tester);
    expect(find.text('Photo trip'), findsOneWidget);

    await tester.tap(find.byTooltip('Trip options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete trip'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle(tester);

    expect(find.text('Photo trip'), findsNothing);
    expect(File(kept).existsSync(), isFalse);
    await tester.runAsync(db.close);
  });
}
