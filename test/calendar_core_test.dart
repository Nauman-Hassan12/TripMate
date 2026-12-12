import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/models/itinerary_item.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/utils/itinerary_dates.dart';

import 'old_schemas.dart';

const hunza = Trip(
  id: 1,
  name: 'Hunza',
  destination: 'Hunza',
  startDate: '2026-12-22',
  endDate: '2026-12-26',
  budget: 80000,
);

ItineraryItem item(
  String title, {
  String date = '',
  String time = '',
  String endTime = '',
  int? id,
}) => ItineraryItem(
  id: id,
  tripId: 1,
  day: '',
  time: time,
  title: title,
  notes: '',
  date: date,
  endTime: endTime,
);

void main() {
  group('trip dates', () {
    test('every date of the trip, first to last', () {
      expect(tripDates('2026-12-22', '2026-12-26').map((d) => d.day), [
        22,
        23,
        24,
        25,
        26,
      ]);
      expect(tripDates('2026-12-22', '2026-12-22'), hasLength(1)); // one day
      expect(tripDates('2026-12-30', '2027-01-02'), hasLength(4)); // year end
      expect(tripDates('Not set', '2026-12-22'), isEmpty);
      expect(tripDates('2026-12-22', '2026-12-20'), isEmpty);
    });

    test('day numbers, first and last day, outside the trip', () {
      expect(dayNumber('2026-12-22', hunza.startDate, hunza.endDate), 1);
      expect(dayNumber('2026-12-26', hunza.startDate, hunza.endDate), 5);
      expect(dayNumber('2026-12-27', hunza.startDate, hunza.endDate), isNull);
      expect(dayNumber('2026-12-21', hunza.startDate, hunza.endDate), isNull);
      expect(dayNumber('', hunza.startDate, hunza.endDate), isNull);
      expect(dayLabelFor('2026-12-24', hunza), 'Day 3');
    });

    test('daylight saving does not shift the days', () {
      // Europe and the US change clocks in late March.
      expect(tripDates('2026-03-27', '2026-03-31'), hasLength(5));
      expect(dayNumber('2026-03-31', '2026-03-27', '2026-03-31'), 5);
    });

    test('headings and time ranges', () {
      expect(formatDayHeading(DateTime(2026, 12, 22)), 'Tuesday, 22 December');
      expect(
        activityTimeRange(item('x', time: '09:00', endTime: '11:30')),
        '9:00 AM – 11:30 AM',
      );
      expect(activityTimeRange(item('x', time: '14:00')), '2:00 PM');
      expect(activityTimeRange(item('x')), '');
      expect(validateEndTime('09:00', '08:00'), contains('before'));
      expect(validateEndTime('', '08:00'), 'Set a start time first');
      expect(validateEndTime('09:00', '09:00'), isNull);
      expect(validateEndTime('09:00', ''), isNull);
    });
  });

  group('old "Day N" labels', () {
    test('are matched to trip dates only when it is safe', () {
      String map(String label) =>
          legacyDayToDate(label, hunza.startDate, hunza.endDate);
      expect(map('Day 1'), '2026-12-22');
      expect(map('day3'), '2026-12-24');
      expect(map(' 5 '), '2026-12-26');
      expect(map('Day 6'), ''); // longer than the trip
      expect(map('Day 0'), '');
      expect(map('Arrival'), '');
      expect(map('Day 1 morning'), '');
      expect(legacyDayToDate('Day 1', 'Not set', 'Not set'), '');
    });
  });

  group('calendar order', () {
    test('by date; timed first by time; untimed after; ties stable', () {
      final items = [
        item('No time A', date: '2026-12-23', id: 5),
        item('Lunch', date: '2026-12-23', time: '13:00', id: 4),
        item('Unscheduled', id: 1),
        item('Breakfast', date: '2026-12-23', time: '08:00', id: 3),
        item('Drive', date: '2026-12-22', id: 6),
        item('No time B', date: '2026-12-23', id: 2),
        item('Lunch 2', date: '2026-12-23', time: '13:00', id: 7),
      ]..sort(compareActivities);
      expect(items.map((i) => i.title), [
        'Drive',
        'Breakfast',
        'Lunch',
        'Lunch 2',
        'No time B',
        'No time A',
        'Unscheduled',
      ]);
    });

    test('activities outside new trip dates are found', () {
      final items = [
        item('First day', date: '2026-12-22', id: 1),
        item('Last day', date: '2026-12-26', id: 2),
        item('Unscheduled', id: 3),
      ];
      expect(
        activitiesOutside(items, '2026-12-22', '2026-12-24').map((i) => i.id),
        [2],
      );
      expect(activitiesOutside(items, '2026-12-22', '2026-12-26'), isEmpty);
    });
  });

  group('database (v10)', () {
    late Directory dir;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });
    setUp(() => dir = Directory.systemTemp.createTempSync('tripmate_v10'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('v9 upgrades to v10: old labels mapped, the rest kept', () async {
      final path = join(dir.path, 'v9.db');
      final old = await createOldDatabase(path, 9);
      await old.insert('trips', {...hunza.toMap()..remove('id')});
      await old.insert('trips', {
        'name': 'No dates',
        'destination': 'Swat',
        'startDate': 'Not set',
        'endDate': 'Not set',
        'budget': 1,
      });
      for (final (trip, day, title) in [
        (1, 'Day 1', 'Drive from Islamabad'),
        (1, 'Day 3', 'Attabad Lake'),
        (1, 'Day 9', 'Too late'),
        (1, 'Arrival', 'Check in'),
        (2, 'Day 1', 'Undated trip'),
      ]) {
        await old.insert('itinerary', {
          'tripId': trip,
          'day': day,
          'time': '09:00',
          'title': title,
          'notes': 'n',
        });
      }
      await old.close();

      final db = await TripDatabase.openAt(path);
      expect(await db.getVersion(), TripDatabase.schemaVersion);
      final rows = {for (final r in await db.query('itinerary')) r['title']: r};
      expect(rows, hasLength(5)); // nothing deleted
      expect(rows['Drive from Islamabad']!['date'], '2026-12-22');
      expect(rows['Attabad Lake']!['date'], '2026-12-24');
      expect(rows['Too late']!['date'], '');
      expect(rows['Check in']!['date'], '');
      expect(rows['Undated trip']!['date'], '');
      // Everything else is kept exactly.
      expect(rows['Too late']!['day'], 'Day 9');
      expect(rows['Attabad Lake']!['time'], '09:00');
      expect(rows['Attabad Lake']!['notes'], 'n');
      expect(rows['Attabad Lake']!['endTime'], '');
      expect(rows['Attabad Lake']!['location'], '');
      await db.close();
    });

    test('every older version upgrades to the same schema', () async {
      final fresh = await TripDatabase.openAt(join(dir.path, 'fresh.db'));
      final expected = await describeSchema(fresh);
      await fresh.close();
      for (var v = 1; v < TripDatabase.schemaVersion; v++) {
        final path = join(dir.path, 'v$v.db');
        await (await createOldDatabase(path, v)).close();
        final db = await TripDatabase.openAt(path);
        expect(await describeSchema(db), expected, reason: 'from v$v');
        await db.close();
      }
    });

    test('changing trip dates can unschedule activities atomically', () async {
      final db = await TripDatabase.openAt(join(dir.path, 'cal.db'));
      TripDatabase.useDatabaseForTesting(db);
      final store = TripDatabase.instance;
      final id = await store.add(hunza);
      final t = Trip(
        id: id,
        name: hunza.name,
        destination: hunza.destination,
        startDate: hunza.startDate,
        endDate: hunza.endDate,
        budget: hunza.budget,
      );
      for (final (title, date) in [
        ('Drive', '2026-12-22'),
        ('Lake', '2026-12-24'),
        ('Fly home', '2026-12-26'),
      ]) {
        await store.addItem(
          ItineraryItem(
            tripId: id,
            day: dayLabelFor(date, t),
            time: '',
            title: title,
            notes: '',
            date: date,
          ),
        );
      }
      var items = await store.getItems(id);
      expect(items.map((i) => i.title), ['Drive', 'Lake', 'Fly home']);

      // Trip moved one day later and shortened to 3 days (23–25 Dec).
      final moved = Trip(
        id: id,
        name: t.name,
        destination: t.destination,
        startDate: '2026-12-23',
        endDate: '2026-12-25',
        budget: t.budget,
      );
      final outside = activitiesOutside(items, moved.startDate, moved.endDate);
      expect(outside.map((i) => i.title), ['Drive', 'Fly home']);
      await store.update(moved, unschedule: [for (final i in outside) i.id!]);

      items = await store.getItems(id);
      final byTitle = {for (final i in items) i.title: i};
      expect(byTitle['Lake']!.date, '2026-12-24');
      expect(byTitle['Lake']!.day, 'Day 2'); // label follows the new start
      expect(byTitle['Drive']!.isScheduled, isFalse);
      expect(byTitle['Fly home']!.isScheduled, isFalse);
      expect(items.last.isScheduled, isFalse); // unscheduled go last
      await db.close();
    });
  });
}
