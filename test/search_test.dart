import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/models/booking.dart';
import 'package:tripmate/models/expense.dart';
import 'package:tripmate/models/itinerary_item.dart';
import 'package:tripmate/models/participant.dart';
import 'package:tripmate/models/search_filters.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/screens/bookings_screen.dart';
import 'package:tripmate/screens/expenses_screen.dart';
import 'package:tripmate/screens/itinerary_screen.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 150));
  }
  await tester.pumpAndSettle();
}

void main() {
  late Directory dir;
  late Database db;
  late TripDatabase store;
  late Trip trip;
  late int ali, sara;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('tripmate_search');
    db = await TripDatabase.openAt(join(dir.path, 's.db'));
    TripDatabase.useDatabaseForTesting(db);
    store = TripDatabase.instance;
    final id = await store.add(
      const Trip(
        name: 'Hunza',
        destination: 'Hunza',
        startDate: '2026-12-22',
        endDate: '2026-12-26',
        budget: 100000,
      ),
    );
    trip = (await store.getTrips()).single;
    ali = await store.addParticipant(Participant(tripId: id, name: 'Ali'));
    sara = await store.addParticipant(Participant(tripId: id, name: 'Sara'));
    Future<void> add(
      String title,
      double amount,
      String category,
      String date, {
      String notes = '',
      int? paidBy,
      List<int> shared = const [],
      SplitMethod method = SplitMethod.equal,
      Map<int, int> amounts = const {},
    }) => store
        .addExpense(
          Expense(
            tripId: id,
            title: title,
            amount: amount,
            category: category,
            date: date,
            notes: notes,
            paidBy: paidBy,
            sharedWith: shared,
            splitMethod: method,
            shareAmounts: amounts,
          ),
        )
        .then((_) {});
    await add(
      'Hotel Eagle Nest',
      30000,
      'Accommodation',
      '2026-12-22',
      paidBy: ali,
      shared: [ali, sara],
    );
    await add(
      'Jeep to Khunjerab',
      9000,
      'Transport',
      '2026-12-24',
      notes: 'Shared jeep',
      paidBy: sara,
      shared: [ali, sara],
      method: SplitMethod.amount,
      amounts: {ali: 600000, sara: 300000},
    );
    await add('Apricot cake', 800, 'Food', '2026-12-25', notes: 'Cafe Hunza');
    await add('50% off scarf', 1500, 'Shopping', '2026-12-26');
    await add('Hotel_Old', 100, 'Accommodation', '2026-11-01');
  });

  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  Future<List<String>> titles(ExpenseFilter f, {DateTime? today}) async => [
    for (final e in await store.searchExpenses(trip.id!, f, today: today))
      e.title,
  ];

  group('expense search (SQL)', () {
    test('exact, partial and any case', () async {
      expect(await titles(const ExpenseFilter(query: 'Apricot cake')), [
        'Apricot cake',
      ]);
      expect(await titles(const ExpenseFilter(query: 'jeep')), [
        'Jeep to Khunjerab',
      ]);
      expect(await titles(const ExpenseFilter(query: 'HOTEL')), [
        'Hotel Eagle Nest',
        'Hotel_Old',
      ]);
    });

    test('notes, category and people names', () async {
      expect(await titles(const ExpenseFilter(query: 'cafe')), [
        'Apricot cake',
      ]);
      expect(await titles(const ExpenseFilter(query: 'transport')), [
        'Jeep to Khunjerab',
      ]);
      // Sara paid the jeep and shares the hotel.
      expect(await titles(const ExpenseFilter(query: 'sara')), [
        'Jeep to Khunjerab',
        'Hotel Eagle Nest',
      ]);
    });

    test('special characters match literally, not as wildcards', () async {
      expect(TripDatabase.likePattern(r' 5%_\ '), r'%5\%\_\\%');
      expect(await titles(const ExpenseFilter(query: '50%')), [
        '50% off scarf',
      ]);
      expect(await titles(const ExpenseFilter(query: '%')), ['50% off scarf']);
      expect(await titles(const ExpenseFilter(query: '_')), ['Hotel_Old']);
      expect(await titles(const ExpenseFilter(query: "'; DROP TABLE x")), []);
      expect(await store.getExpenses(trip.id!), hasLength(5)); // intact
    });

    test('several filters together', () async {
      final f = ExpenseFilter(
        query: 'hotel',
        category: 'Accommodation',
        paidBy: ali,
        datePreset: DatePreset.custom,
        from: DateTime(2026, 12, 20),
        to: DateTime(2026, 12, 31),
      );
      expect(await titles(f), ['Hotel Eagle Nest']);
      expect(f.activeFilters, 3);
      expect(await titles(f.without('date')), ['Hotel Eagle Nest']);
      // Without payer and dates, the old hotel matches too.
      expect(await titles(f.without('paidBy').without('date')), [
        'Hotel Eagle Nest',
        'Hotel_Old',
      ]);
    });

    test('amount range and split method', () async {
      expect(
        await titles(const ExpenseFilter(minAmount: 1000, maxAmount: 10000)),
        ['50% off scarf', 'Jeep to Khunjerab'],
      );
      expect(
        await titles(const ExpenseFilter(splitMethod: SplitMethod.amount)),
        ['Jeep to Khunjerab'],
      );
      // Unsplit expenses are not "equal splits".
      expect(
        await titles(const ExpenseFilter(splitMethod: SplitMethod.equal)),
        ['Hotel Eagle Nest'],
      );
    });

    test('date presets', () async {
      final christmas = DateTime(2026, 12, 25); // a Friday
      expect(
        await titles(
          const ExpenseFilter(datePreset: DatePreset.today),
          today: christmas,
        ),
        ['Apricot cake'],
      );
      expect(
        await titles(
          const ExpenseFilter(datePreset: DatePreset.thisWeek),
          today: christmas,
        ),
        // Monday 21 to Sunday 27 December.
        [
          '50% off scarf',
          'Apricot cake',
          'Jeep to Khunjerab',
          'Hotel Eagle Nest',
        ],
      );
      expect(
        await titles(
          const ExpenseFilter(datePreset: DatePreset.thisMonth),
          today: DateTime(2026, 11, 30),
        ),
        ['Hotel_Old'],
      );
      expect(presetRange(DatePreset.thisMonth, DateTime(2026, 12, 31)), (
        from: '2026-12-01',
        to: '2026-12-31',
      ));
      expect(presetRange(DatePreset.thisWeek, DateTime(2026, 12, 28)), (
        from: '2026-12-28', // a Monday
        to: '2027-01-03',
      ));
    });

    test('no matches, and a large list', () async {
      expect(await titles(const ExpenseFilter(query: 'zzz')), isEmpty);
      await db.transaction((txn) async {
        for (var i = 0; i < 1000; i++) {
          await txn.insert('expenses', {
            'tripId': trip.id,
            'title': i % 10 == 0 ? 'Tea stop $i' : 'Item $i',
            'amount': i + 1,
            'category': 'Food',
            'date': '2026-12-23',
            'notes': '',
          });
        }
      });
      final watch = Stopwatch()..start();
      final found = await titles(const ExpenseFilter(query: 'tea stop'));
      watch.stop();
      expect(found, hasLength(100));
      expect(watch.elapsedMilliseconds, lessThan(2000));
    });
  });

  group('booking and activity search (SQL)', () {
    setUp(() async {
      for (final b in [
        Booking(
          tripId: trip.id!,
          type: 'Hotel',
          title: 'Eagle Nest',
          reference: 'R-778',
          date: '2026-12-22',
        ),
        Booking(
          tripId: trip.id!,
          type: 'Flight',
          title: 'PIA to Gilgit',
          reference: 'XK9P2',
          date: '2026-12-21',
          notes: 'Window seat',
        ),
        Booking(tripId: trip.id!, type: 'Bus', title: 'Daewoo back'),
      ]) {
        await store.addBooking(b);
      }
      for (final (title, date, time, location) in [
        ('Attabad Lake', '2026-12-23', '10:00', 'Gojal'),
        ('Baltit Fort', '2026-12-24', '', 'Karimabad'),
        ('Old note', '', '', ''),
      ]) {
        await store.addItem(
          ItineraryItem(
            tripId: trip.id!,
            day: '',
            date: date,
            time: time,
            title: title,
            notes: 'Bring camera',
            location: location,
          ),
        );
      }
    });

    test('bookings by reference, notes, type chips and dates', () async {
      Future<List<String>> find(BookingFilter f) async => [
        for (final b in await store.searchBookings(trip.id!, f)) b.title,
      ];
      expect(await find(const BookingFilter(query: 'xk9')), ['PIA to Gilgit']);
      expect(await find(const BookingFilter(query: 'window')), [
        'PIA to Gilgit',
      ]);
      expect(await find(const BookingFilter(types: {'Hotel', 'Bus'})), [
        'Eagle Nest',
        'Daewoo back', // undated last
      ]);
      expect(
        await find(
          BookingFilter(
            from: DateTime(2026, 12, 22),
            to: DateTime(2026, 12, 31),
          ),
        ),
        ['Eagle Nest'],
      );
    });

    test('activities by location, time and dates', () async {
      Future<List<String>> find(ActivityFilter f) async => [
        for (final i in await store.searchActivities(trip.id!, f)) i.title,
      ];
      expect(await find(const ActivityFilter(query: 'karim')), ['Baltit Fort']);
      expect(await find(const ActivityFilter(query: 'camera')), [
        'Attabad Lake',
        'Baltit Fort',
        'Old note',
      ]);
      expect(await find(const ActivityFilter(time: TimeFilter.timed)), [
        'Attabad Lake',
      ]);
      expect(await find(const ActivityFilter(time: TimeFilter.untimed)), [
        'Baltit Fort',
        'Old note',
      ]);
      expect(
        await find(
          ActivityFilter(
            from: DateTime(2026, 12, 24),
            to: DateTime(2026, 12, 26),
          ),
        ),
        ['Baltit Fort'],
      );
    });
  });

  group('search on the screens', () {
    void phone(WidgetTester tester) {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('expenses: live search, filter chips, no matches', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: ExpensesScreen(
            tripId: trip.id!,
            tripName: trip.name,
            tripBudget: trip.budget,
          ),
        ),
      );
      await settle(tester);
      expect(find.text('Apricot cake'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'hotel');
      await settle(tester);
      expect(find.text('2 of 5 expenses · PKR 30,100'), findsOneWidget);
      expect(find.text('Apricot cake'), findsNothing);
      // The budget summary still counts every expense.
      expect(find.text('PKR 41,400'), findsOneWidget);

      // Add a category filter from the sheet.
      await tester.tap(find.byTooltip('Filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Accommodation'));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('minAmount')), '1000');
      await tester.ensureVisible(find.text('Show results'));
      await tester.tap(find.text('Show results'));
      await settle(tester);
      expect(find.widgetWithText(InputChip, 'Accommodation'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Min PKR 1,000'), findsOneWidget);
      expect(find.text('Hotel Eagle Nest'), findsOneWidget);
      expect(find.text('Hotel_Old'), findsNothing);

      // Removing one filter chip widens the results again.
      final removeMin = find.descendant(
        of: find.widgetWithText(InputChip, 'Min PKR 1,000'),
        matching: find.byIcon(Icons.clear),
      );
      await tester.ensureVisible(removeMin);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(InputChip, 'Min PKR 1,000'),
          matching: find.byIcon(Icons.clear),
        ),
      );
      await settle(tester);
      expect(find.text('2 of 5 expenses · PKR 30,100'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'nothing like this');
      await settle(tester);
      expect(find.text('No matching expenses found.'), findsWidgets);
      await tester.ensureVisible(find.text('Clear search and filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear search and filters'));
      await settle(tester);
      expect(find.byType(InputChip), findsNothing);
      expect(find.textContaining('of 5 expenses'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Apricot cake'),
        -200, // scroll back up
        scrollable: find.byType(Scrollable).last,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('bookings: type chips and search', (tester) async {
      phone(tester);
      await tester.runAsync(() async {
        await store.addBooking(
          Booking(tripId: trip.id!, type: 'Hotel', title: 'Eagle Nest'),
        );
        await store.addBooking(
          Booking(
            tripId: trip.id!,
            type: 'Flight',
            title: 'PIA',
            reference: 'XK9P2',
          ),
        );
      });
      await tester.pumpWidget(MaterialApp(home: BookingsScreen(trip: trip)));
      await settle(tester);
      await tester.ensureVisible(find.widgetWithText(FilterChip, 'Flight'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Flight'));
      await settle(tester);
      expect(find.text('PIA'), findsOneWidget);
      expect(find.text('Eagle Nest'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'eagle');
      await settle(tester);
      expect(find.text('No matching bookings found.'), findsOneWidget);
      await tester.tap(find.text('Clear search and filters'));
      await settle(tester);
      expect(find.text('PIA'), findsOneWidget);
      expect(find.text('Eagle Nest'), findsOneWidget);
    });

    testWidgets('itinerary: a result opens its day, highlighted', (
      tester,
    ) async {
      phone(tester);
      int? lakeId;
      await tester.runAsync(() async {
        lakeId = await store.addItem(
          ItineraryItem(
            tripId: trip.id!,
            day: 'Day 2',
            date: '2026-12-23',
            time: '10:00',
            title: 'Attabad Lake',
            notes: '',
            location: 'Gojal',
          ),
        );
        await store.addItem(
          ItineraryItem(
            tripId: trip.id!,
            day: 'Day 1',
            date: '2026-12-22',
            time: '',
            title: 'Arrive',
            notes: '',
          ),
        );
      });
      await tester.pumpWidget(MaterialApp(home: ItineraryScreen(trip: trip)));
      await settle(tester);

      await tester.tap(find.byTooltip('Search activities'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'gojal');
      await settle(tester);
      expect(
        find.text('23 Dec 2026 · Day 2 · 10:00 AM\nAt Gojal'),
        findsOneWidget,
      );
      await tester.tap(find.text('Attabad Lake'));
      await settle(tester);

      // Back on the plan: only 23 December, with the activity highlighted.
      expect(find.text('Wednesday, 23 December – Day 2'), findsOneWidget);
      expect(find.text('Arrive'), findsNothing);
      final card = tester.widget<Card>(
        find.byKey(ValueKey('activity-$lakeId')),
      );
      expect(card.color, isNotNull);
    });
  });
}
