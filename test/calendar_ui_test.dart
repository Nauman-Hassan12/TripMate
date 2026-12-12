import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/main.dart';
import 'package:tripmate/models/itinerary_item.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/screens/activity_form_dialog.dart';
import 'package:tripmate/screens/itinerary_screen.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}

void main() {
  late Directory dir;
  late Database db;
  late Trip trip;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('tripmate_cal');
    db = await TripDatabase.openAt(join(dir.path, 'c.db'));
    TripDatabase.useDatabaseForTesting(db);
    const t = Trip(
      name: 'Hunza',
      destination: 'Hunza Valley',
      startDate: '2026-12-22',
      endDate: '2026-12-26',
      budget: 80000,
    );
    final id = await TripDatabase.instance.add(t);
    trip = (await TripDatabase.instance.getTrips()).firstWhere(
      (x) => x.id == id,
    );
  });

  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> addActivity(String title, String date, [String time = '']) =>
      TripDatabase.instance.addItem(
        ItineraryItem(
          tripId: trip.id!,
          day: '',
          date: date,
          time: time,
          title: title,
          notes: '',
        ),
      );

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('date strip: every trip day, dots, one day at a time', (
    tester,
  ) async {
    phone(tester);
    await tester.runAsync(() async {
      await addActivity('Drive from Islamabad', '2026-12-22', '06:00');
      await addActivity('Attabad Lake', '2026-12-24', '10:00');
    });
    await tester.pumpWidget(MaterialApp(home: ItineraryScreen(trip: trip)));
    await settle(tester);

    // All five days are offered, labelled with weekday and day number.
    for (final key in [
      '2026-12-22',
      '2026-12-23',
      '2026-12-24',
      '2026-12-25',
      '2026-12-26',
    ]) {
      expect(find.byKey(ValueKey('day-$key')), findsOneWidget);
    }
    expect(find.bySemanticsLabel('Tue 22 Day 1'), findsOneWidget);
    expect(find.text('Wednesday, 23 December – Day 2'), findsOneWidget);
    expect(find.text('Nothing planned for this day yet.'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('day-2026-12-24')));
    await tester.pumpAndSettle();
    expect(find.text('Attabad Lake'), findsOneWidget);
    expect(find.text('Drive from Islamabad'), findsNothing);
    expect(find.text('Thursday, 24 December – Day 3'), findsOneWidget);
    expect(tester.takeException(), isNull); // fits a small phone
  });

  testWidgets('adding on a selected day presets that date', (tester) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(home: ItineraryScreen(trip: trip)));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('day-2026-12-25')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    expect(find.text('Friday, 25 December · Day 4'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Rakaposhi view');
    await tester.enterText(find.byType(TextFormField).at(1), 'Ghulmet');
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect(find.text('Rakaposhi view'), findsOneWidget);
    expect(find.text('Day 4\nAt Ghulmet'), findsOneWidget);
    final saved = (await tester.runAsync(
      () => TripDatabase.instance.getItems(trip.id!),
    ))!.single;
    expect(saved.date, '2026-12-25');
    expect(saved.location, 'Ghulmet');
    expect(saved.day, 'Day 4');
  });

  testWidgets('the date picker only offers the trip dates', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => ActivityFormDialog(trip: trip),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Date'));
    await tester.pumpAndSettle();
    final picker = tester.widget<DatePickerDialog>(
      find.byType(DatePickerDialog),
    );
    expect(picker.firstDate, DateTime(2026, 12, 22));
    expect(picker.lastDate, DateTime(2026, 12, 26));
  });

  testWidgets('changing the date moves the activity to that day', (
    tester,
  ) async {
    phone(tester);
    await tester.runAsync(() => addActivity('Lake', '2026-12-23'));
    await tester.pumpWidget(MaterialApp(home: ItineraryScreen(trip: trip)));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('day-2026-12-23')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lake'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Date'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.text('26'),
      ),
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await settle(tester);

    // The screen follows the activity to its new day.
    expect(find.text('Saturday, 26 December – Day 5'), findsOneWidget);
    expect(find.text('Lake'), findsOneWidget);

    // Deleting asks first.
    await tester.tap(find.byTooltip('Activity options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete "Lake"?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle(tester);
    expect(find.text('Lake'), findsNothing);
  });

  testWidgets('shortening a trip asks before unscheduling activities', (
    tester,
  ) async {
    phone(tester);
    await tester.runAsync(() async {
      await addActivity('Drive', '2026-12-22');
      await addActivity('Fly home', '2026-12-26');
    });
    await tester.pumpWidget(const TripMate());
    await settle(tester);

    Future<void> editEndDateTo(String day) async {
      await tester.tap(find.byTooltip('Trip options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('endDateField')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(day));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await settle(tester);
    }

    // Cancel keeps everything as it was.
    await editEndDateTo('24');
    expect(find.text('1 activity is outside the new dates'), findsOneWidget);
    expect(find.text('• Fly home (26 Dec 2026)'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    var saved = (await tester.runAsync(
      () => TripDatabase.instance.getTrips(),
    ))!;
    expect(saved.single.endDate, '2026-12-26');

    // Saving moves it to "Not scheduled"; nothing is deleted.
    await editEndDateTo('24');
    await tester.tap(find.text('Save and unschedule'));
    await settle(tester);
    saved = (await tester.runAsync(() => TripDatabase.instance.getTrips()))!;
    expect(saved.single.endDate, '2026-12-24');
    final items = (await tester.runAsync(
      () => TripDatabase.instance.getItems(trip.id!),
    ))!;
    expect(items.map((i) => (i.title, i.date)), [
      ('Drive', '2026-12-22'),
      ('Fly home', ''),
    ]);
  });
}
