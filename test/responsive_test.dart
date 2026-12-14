// The screens added or changed for the five advanced features, opened on a
// small phone (360 x 740) and the same phone held sideways (800 x 360).
// A layout overflow ("RenderFlex overflowed") fails the test.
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
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/screens/balances_screen.dart';
import 'package:tripmate/screens/bookings_screen.dart';
import 'package:tripmate/screens/expense_form_dialog.dart';
import 'package:tripmate/screens/expenses_screen.dart';
import 'package:tripmate/screens/itinerary_screen.dart';
import 'package:tripmate/screens/settings_screen.dart';
import 'package:tripmate/screens/trip_overview_screen.dart';
import 'package:tripmate/screens/trip_report_screen.dart';
import 'package:tripmate/utils/backup_service.dart';
import 'package:tripmate/utils/photo_store.dart';

const sizes = {'phone': Size(360, 740), 'sideways': Size(800, 360)};

Future<void> settle(WidgetTester tester, [Finder? until]) async {
  for (
    var i = 0;
    i < 6 || (i < 40 && until != null && until.evaluate().isEmpty);
    i++
  ) {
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
  late List<int> people;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    TripReportScreen.buildInBackground = false;
  });

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('tripmate_responsive');
    db = await TripDatabase.openAt(join(dir.path, 'r.db'));
    TripDatabase.useDatabaseForTesting(db);
    PhotoStore.folderForTesting = join(dir.path, 'photos');
    LastBackupInfo.folderForTesting = dir.path;
    final store = TripDatabase.instance;
    final id = await store.add(
      const Trip(
        name: 'A rather long trip name for the northern areas of Pakistan',
        destination: 'Hunza and Skardu via the Karakoram Highway',
        startDate: '2026-12-22',
        endDate: '2026-12-30',
        budget: 150000,
      ),
    );
    trip = (await store.getTrips()).single;
    people = [
      for (final n in ['Ali', 'Sara', 'Usman', 'Muhammad Abdullah Khan'])
        await store.addParticipant(Participant(tripId: id, name: n)),
    ];
    await store.addExpense(
      Expense(
        tripId: id,
        title: 'Jeep hire from Karimabad to Khunjerab Pass and back',
        amount: 9000,
        category: 'Transport',
        date: '2026-12-23',
        paidBy: people[0],
        sharedWith: people.take(3).toList(),
        splitMethod: SplitMethod.amount,
        shareAmounts: {people[0]: 500000, people[1]: 200000, people[2]: 200000},
      ),
    );
    await store.addItem(
      ItineraryItem(
        tripId: id,
        day: 'Day 1',
        time: '09:00',
        endTime: '17:30',
        title: 'Drive from Islamabad to Besham with stops',
        notes: 'Leave early',
        date: '2026-12-22',
        location: 'Karakoram Highway, Besham',
      ),
    );
    await store.addItem(
      ItineraryItem(
        tripId: id,
        day: 'Day 12',
        time: '',
        title: 'Old plan outside the trip',
        notes: '',
      ),
    );
    await store.addBooking(
      Booking(
        tripId: id,
        type: 'Hotel',
        title: 'Eagle Nest Hotel, Duikar',
        reference: 'R-778-XK9P2',
        date: '2026-12-23',
        time: '14:00',
      ),
    );
  });

  tearDown(() async {
    PhotoStore.folderForTesting = null;
    LastBackupInfo.folderForTesting = null;
    await db.close();
    dir.deleteSync(recursive: true);
  });

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    group('$name ${size.width.toInt()} x ${size.height.toInt()}', () {
      void useSize(WidgetTester tester) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
      }

      testWidgets('expenses with search, and the split form', (tester) async {
        useSize(tester);
        await tester.pumpWidget(
          MaterialApp(
            home: ExpensesScreen(
              tripId: trip.id!,
              tripName: trip.name,
              tripBudget: trip.budget,
            ),
          ),
        );
        await settle(tester, find.textContaining('Jeep hire'));
        await tester.enterText(find.byType(TextField).first, 'jeep');
        await settle(tester, find.textContaining('1 of 1'));
        await tester.tap(find.byTooltip('Filters'));
        await settle(tester, find.text('Show results'));
        expect(find.text('Show results'), findsOneWidget);
      });

      testWidgets('expense form in custom-amount mode', (tester) async {
        useSize(tester);
        final saved = (await tester.runAsync(
          () => TripDatabase.instance.getExpenses(trip.id!),
        ))!.single;
        final ps = (await tester.runAsync(
          () => TripDatabase.instance.getParticipants(trip.id!),
        ))!;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showDialog<Object>(
                      context: context,
                      builder: (_) => ExpenseFormDialog(
                        tripId: trip.id!,
                        people: ps,
                        expense: saved,
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await settle(tester);
        expect(find.text('Fully allocated.'), findsOneWidget);
      });

      testWidgets('itinerary date strip and search', (tester) async {
        useSize(tester);
        await tester.pumpWidget(MaterialApp(home: ItineraryScreen(trip: trip)));
        await settle(tester, find.textContaining('Drive from Islamabad'));
        // The legacy "Day 12" activity is outside the trip: it gets the
        // "Not scheduled" chip (key 'day-').
        // On a small phone it is at the far end of the strip: scroll to it.
        final strip = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('day-')),
          150,
          scrollable: strip,
        );
        expect(find.byKey(const ValueKey('day-')), findsOneWidget);
        await tester.tap(find.byTooltip('Search activities'));
        await settle(tester);
        await tester.enterText(find.byType(TextField).first, 'drive');
        await settle(tester, find.textContaining('Drive from Islamabad'));
      });

      testWidgets('bookings with filters', (tester) async {
        useSize(tester);
        await tester.pumpWidget(MaterialApp(home: BookingsScreen(trip: trip)));
        await settle(tester, find.textContaining('Eagle Nest'));
        await tester.enterText(find.byType(TextField).first, 'R-778');
        await settle(tester);
        expect(find.textContaining('Eagle Nest'), findsWidgets);
      });

      testWidgets('overview, balances, report and settings', (tester) async {
        useSize(tester);
        await tester.pumpWidget(
          MaterialApp(home: TripOverviewScreen(trip: trip)),
        );
        await settle(tester, find.text('Generate Trip Report'));

        await tester.pumpWidget(
          MaterialApp(
            home: BalancesScreen(tripId: trip.id!, tripName: trip.name),
          ),
        );
        await settle(tester, find.textContaining('pays'));

        await tester.pumpWidget(
          MaterialApp(home: TripReportScreen(trip: trip)),
        );
        await settle(tester, find.text('Preview'));
        expect(find.text('Preview'), findsOneWidget);

        await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
        await settle(tester, find.text('No backup created yet.'));
        expect(find.text('Restore backup'), findsOneWidget);
      });
    });
  }
}
