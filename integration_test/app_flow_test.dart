// End-to-end check of the five advanced features on a real Android device
// or emulator: real SQLite, real files, and the PDF built in a background
// isolate. Run with:  flutter test integration_test -d emulator-5554
//
// It uses its own database file, so the app's real data is not touched.
// Native share/save/pick screens are not opened here (the test cannot
// press buttons in another app); see README "Testing status" for those.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/main.dart';
import 'package:tripmate/models/expense.dart';
import 'package:tripmate/models/itinerary_item.dart';
import 'package:tripmate/models/participant.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/utils/backup_service.dart';
import 'package:tripmate/utils/settlement.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// Pumps frames in real time until [f] finds something.
  Future<void> waitFor(
    WidgetTester tester,
    Finder f, {
    int seconds = 30,
  }) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (f.evaluate().isEmpty) {
      if (DateTime.now().isAfter(end)) {
        fail('Timed out after ${seconds}s waiting for $f');
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await tester.pump();
    }
  }

  /// Lets real time pass (database, files, animations).
  Future<void> wait(WidgetTester tester, [int ms = 800]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await tester.pump();
    }
  }

  /// Waits (in real time, at most 10 s) until nothing is animating, so a
  /// tap does not land while a dialog or page is still sliding in (Flutter
  /// ignores taps during those transitions).
  Future<void> settleUi(WidgetTester tester) async {
    try {
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 10),
      );
    } on FlutterError {
      // Something animates forever (a spinner): carry on.
    }
  }

  /// Closes the on-screen keyboard (a real phone opens it when typing),
  /// so fields further down the form are not hidden behind it.
  Future<void> hideKeyboard(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await wait(tester, 1000);
    await settleUi(tester);
  }

  Future<void> tapOn(WidgetTester tester, Finder f) async {
    await settleUi(tester);
    await tester.ensureVisible(f);
    await settleUi(tester);
    await tester.tap(f);
    await wait(tester);
    await settleUi(tester);
  }

  late Database raw;

  setUpAll(() async {
    final path = join(await getDatabasesPath(), 'tripmate_device_test.db');
    if (File(path).existsSync()) await deleteDatabase(path);
    raw = await TripDatabase.openAt(path);
    TripDatabase.useDatabaseForTesting(raw);
  });

  tearDownAll(() async {
    final path = raw.path;
    await raw.close();
    await deleteDatabase(path);
  });

  testWidgets('splits, search, calendar, PDF and backup on a device', (
    tester,
  ) async {
    final db = TripDatabase.instance;

    // ---------------------------------------------------- data to start
    final tripId = await db.add(
      const Trip(
        name: 'Hunza Valley',
        destination: 'Hunza',
        startDate: '2026-12-22',
        endDate: '2026-12-26',
        budget: 80000,
      ),
    );
    final ids = [
      for (final n in ['Ali', 'Sara', 'Usman'])
        await db.addParticipant(Participant(tripId: tripId, name: n)),
    ];
    await db.addExpense(
      Expense(
        tripId: tripId,
        title: 'Hotel',
        amount: 30000,
        category: 'Accommodation',
        date: '2026-12-22',
        paidBy: ids[0],
        sharedWith: ids,
      ),
    );
    await db.addItem(
      ItineraryItem(
        tripId: tripId,
        day: 'Day 1',
        time: '09:00',
        title: 'Drive from Islamabad',
        notes: '',
        date: '2026-12-22',
        location: 'Karakoram Highway',
      ),
    );

    await tester.pumpWidget(const TripMate());
    await waitFor(tester, find.text('Hunza Valley'));

    // ------------------------------------- unequal split through the UI
    await tapOn(tester, find.text('Expenses').first);
    await waitFor(tester, find.text('Add expense'));
    await tapOn(tester, find.text('Add expense'));
    await waitFor(tester, find.widgetWithText(TextFormField, 'Title'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Jeep');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount'),
      '9000',
    );
    await hideKeyboard(tester);
    await tapOn(tester, find.text('Not split'));
    // Wait until the menu has opened before choosing the payer.
    await waitFor(tester, find.text('Usman'));
    await wait(tester);
    await tapOn(tester, find.text('Ali').last);
    await tapOn(
      tester,
      find.descendant(
        of: find.byType(SegmentedButton<SplitMethod>),
        matching: find.text('Amount'),
      ),
    );
    final values = ['5000', '2000', '2000'];
    for (final (i, id) in ids.indexed) {
      final box = find.byKey(ValueKey('share-$id'));
      await tester.ensureVisible(box);
      await tester.enterText(box, values[i]);
      await wait(tester, 200);
    }
    await hideKeyboard(tester);
    await waitFor(tester, find.text('Fully allocated.'));
    await tapOn(tester, find.text('Save'));
    await waitFor(tester, find.textContaining('custom amounts for 3'));

    final jeep = (await db.getExpenses(
      tripId,
    )).firstWhere((e) => e.title == 'Jeep');
    expect(jeep.splitMethod, SplitMethod.amount);
    expect(jeep.shareAmounts, {
      ids[0]: 500000,
      ids[1]: 200000,
      ids[2]: 200000,
    });
    final balances = computeBalances(
      await db.getParticipants(tripId),
      await db.getExpenses(tripId),
    );
    expect(balances.fold<int>(0, (a, b) => a + b.net), 0);

    // ------------------------------------------------------------ search
    await tester.enterText(
      find.widgetWithText(TextField, 'Search title, notes, category or person'),
      'jeep',
    );
    await waitFor(tester, find.textContaining('1 of 2 expenses'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Search title, notes, category or person'),
      'zzz_%',
    );
    await waitFor(tester, find.text('No matching expenses found.'));
    await tester.pageBack();
    await wait(tester);

    // ---------------------------------------------------- calendar view
    await tapOn(tester, find.text('Itinerary').first);
    await waitFor(tester, find.textContaining('Tuesday, 22 December'));
    expect(find.text('Drive from Islamabad'), findsOneWidget);
    await tester.pageBack();
    await wait(tester);

    // ------------------------------------- PDF report (background isolate)
    await tapOn(tester, find.text('Hunza Valley').first);
    // The top-bar PDF button (the card lower down opens the same screen).
    await waitFor(tester, find.byTooltip('Generate trip report'));
    await tapOn(tester, find.byTooltip('Generate trip report'));
    await waitFor(tester, find.text('Share'), seconds: 60);
    expect(find.text('Try again'), findsNothing);
    await tester.pageBack();
    await wait(tester);
    await tester.pageBack();
    await wait(tester);

    // ------------------------------------------- backup and restore (IO)
    await tapOn(tester, find.byTooltip('Settings'));
    await waitFor(tester, find.text('Data management'));
    await tapOn(tester, find.text('Create backup'));
    await waitFor(tester, find.text('Backup ready'));
    await tapOn(tester, find.text('Cancel'));

    final backup = await createBackup(db);
    final checked = checkBackup(backup.bytes);
    expect(checked.summary.trips, 1);
    expect(checked.summary.expenses, 2);
    await db.delete(tripId);
    expect(await db.getTrips(), isEmpty);
    await restoreBackup(db, checked);
    final restored = await db.getExpenses(tripId);
    expect(restored.map((e) => e.title).toSet(), {'Hotel', 'Jeep'});
    expect(
      restored.firstWhere((e) => e.title == 'Jeep').shareAmounts,
      jeep.shareAmounts,
    );
    expect((await db.getItems(tripId)).single.date, '2026-12-22');
  });
}
