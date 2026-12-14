import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
import 'package:tripmate/screens/trip_report_screen.dart';
import 'package:tripmate/utils/trip_report.dart';

/// A real 1×1 PNG.
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

ReportFonts fonts() => ReportFonts(
  ByteData.sublistView(
    File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync(),
  ),
  ByteData.sublistView(File('assets/fonts/Roboto-Bold.ttf').readAsBytesSync()),
);

const hunza = Trip(
  id: 1,
  name: 'Hunza Valley',
  destination: 'Hunza',
  startDate: '2026-12-22',
  endDate: '2026-12-26',
  budget: 80000,
);

const people = [
  Participant(id: 1, tripId: 1, name: 'Ali'),
  Participant(id: 2, tripId: 1, name: 'Sara'),
  Participant(id: 3, tripId: 1, name: 'Usman'),
];

Expense expense(
  String title,
  double amount, {
  int id = 0,
  String category = 'Food',
  int? paidBy,
  List<int> shared = const [],
  SplitMethod method = SplitMethod.equal,
  Map<int, int> amounts = const {},
  Map<int, double> percents = const {},
}) => Expense(
  id: id,
  tripId: 1,
  title: title,
  amount: amount,
  category: category,
  date: '2026-12-23',
  paidBy: paidBy,
  sharedWith: shared,
  splitMethod: method,
  shareAmounts: amounts,
  sharePercents: percents,
);

/// A full trip: unequal splits, bookings and several itinerary days.
TripReportData fullTrip({Uint8List? photo, Trip trip = hunza}) =>
    TripReportData(
      trip: trip,
      people: people,
      expenses: [
        expense(
          'Hotel Eagle Nest',
          30000,
          id: 1,
          category: 'Accommodation',
          paidBy: 1,
          shared: [1, 2, 3],
        ),
        expense(
          'Jeep',
          9000,
          id: 2,
          category: 'Transport',
          paidBy: 2,
          shared: [1, 2, 3],
          method: SplitMethod.amount,
          amounts: {1: 300000, 2: 300000, 3: 300000},
        ),
        expense(
          'Dinner',
          6000,
          id: 3,
          paidBy: 3,
          shared: [1, 2],
          method: SplitMethod.percent,
          percents: {1: 50, 2: 50},
        ),
        expense('Snacks', 500, id: 4),
      ],
      itinerary: [
        for (final (i, (date, title)) in [
          ('2026-12-22', 'Drive from Islamabad'),
          ('2026-12-23', 'Attabad Lake'),
          ('2026-12-24', 'Baltit Fort'),
          ('', 'Old unscheduled idea'),
        ].indexed)
          ItineraryItem(
            id: i + 1,
            tripId: 1,
            day: '',
            date: date,
            time: i == 0 ? '06:00' : '',
            title: title,
            notes: '',
            location: 'Hunza',
          ),
      ],
      bookings: const [
        Booking(
          id: 1,
          tripId: 1,
          type: 'Hotel',
          title: 'Eagle Nest',
          reference: 'R-778',
          date: '2026-12-22',
        ),
        Booking(id: 2, tripId: 1, type: 'Bus', title: 'Daewoo'),
      ],
      coverPhoto: photo,
      generatedAt: DateTime(2026, 12, 12, 14, 30),
    );

/// True if the (uncompressed) PDF contains an embedded picture.
bool hasImage(Uint8List b) =>
    RegExp(r'/Subtype\s*/Image').hasMatch(latin1.decode(b));

bool looksLikePdf(Uint8List b) =>
    String.fromCharCodes(b.take(5)) == '%PDF-' &&
    String.fromCharCodes(b.skip(b.length - 8)).contains('%%EOF');

void main() {
  group('report content', () {
    test('file name is safe and readable', () {
      expect(reportFileName(hunza), 'TripMate_Hunza_Valley_Trip_Report.pdf');
      final odd = Trip(
        name: ' Naran / Kaghan: 2026! ',
        destination: 'x',
        startDate: '',
        endDate: '',
        budget: 0,
      );
      expect(reportFileName(odd), 'TripMate_Naran_Kaghan_2026_Trip_Report.pdf');
      final urdu = Trip(
        name: 'سفر',
        destination: 'x',
        startDate: '',
        endDate: '',
        budget: 0,
      );
      expect(reportFileName(urdu), 'TripMate_Trip_Trip_Report.pdf');
    });

    test('uses the app\'s own settle-up, including unequal splits', () {
      final c = TripReportContent(fullTrip());
      // Ali paid 30,000, Sara 9,000, Usman 6,000.
      // Shares: Ali 10,000+3,000+3,000 = 16,000; Sara 16,000; Usman 13,000.
      expect(
        {for (final b in c.balances) b.person.name: b.net},
        {'Ali': 1400000, 'Sara': -700000, 'Usman': -700000},
      );
      expect(c.settleUpLines, [
        'Sara pays Ali PKR 7,000.',
        'Usman pays Ali PKR 7,000.',
      ]);
      expect(c.settlementStatus, '2 payments needed to settle up');
      expect(c.splitLabel(fullTrip().expenses[1]), 'Custom amount (3)');
      expect(c.splitLabel(fullTrip().expenses[2]), 'Percentage (2)');
      expect(c.splitLabel(fullTrip().expenses[3]), 'Not split');
      expect(c.duration, '5 days');
    });

    test('everyone settled is said explicitly', () {
      final c = TripReportContent(
        TripReportData(
          trip: hunza,
          people: people.take(2).toList(),
          expenses: [
            expense('Tea', 200, paidBy: 1, shared: [1]),
          ],
          generatedAt: DateTime(2026, 12, 12),
        ),
      );
      expect(c.settleUpLines, isEmpty);
      expect(c.settlementStatus, 'Everyone is settled up.');
    });
  });

  group('PDF', () {
    late Directory out;
    setUpAll(() => out = Directory.systemTemp.createTempSync('tripmate_pdf'));
    tearDownAll(() => out.deleteSync(recursive: true));

    Future<Uint8List> build(
      TripReportData d,
      String name, {
      bool compress = true,
    }) async {
      final bytes = await buildTripReport(d, fonts(), compress: compress);
      File(join(out.path, name)).writeAsBytesSync(bytes);
      expect(looksLikePdf(bytes), isTrue, reason: name);
      return bytes;
    }

    test('an empty trip still makes a proper report', () async {
      final bytes = await build(
        TripReportData(
          trip: const Trip(
            id: 9,
            name: 'Empty',
            destination: 'Nowhere',
            startDate: '2026-12-22',
            endDate: '2026-12-22',
            budget: 0, // zero budget: no division by zero
          ),
          generatedAt: DateTime(2026, 12, 12),
        ),
        'empty.pdf',
      );
      expect(countPdfPages(bytes), greaterThanOrEqualTo(2)); // cover + body
    });

    test('full trip with unequal splits, bookings and many days', () async {
      final bytes = await build(fullTrip(), 'full.pdf');
      expect(countPdfPages(bytes), greaterThanOrEqualTo(3));
    });

    test('a cover photo is embedded; a broken one falls back', () async {
      // Uncompressed, so the image object can be seen in the file.
      final withPhoto = await build(
        fullTrip(photo: png),
        'photo.pdf',
        compress: false,
      );
      final without = await build(fullTrip(), 'nophoto.pdf', compress: false);
      expect(hasImage(withPhoto), isTrue);
      expect(hasImage(without), isFalse);

      final broken = await build(
        fullTrip(photo: Uint8List.fromList([1, 2, 3, 4])),
        'broken.pdf',
        compress: false,
      );
      expect(hasImage(broken), isFalse);
      expect(countPdfPages(broken), countPdfPages(without));
    });

    test('many expenses and long text flow onto more pages', () async {
      final long = 'A very long expense description ' * 12;
      final d = fullTrip(
        trip: const Trip(
          id: 1,
          name:
              'Northern Areas grand family adventure through Hunza, Skardu, '
              'Fairy Meadows and the Khunjerab Pass with everyone',
          destination: 'Gilgit-Baltistan',
          startDate: '2026-12-22',
          endDate: '2027-01-10',
          budget: 500000,
        ),
      );
      final many = TripReportData(
        trip: d.trip,
        people: d.people,
        itinerary: d.itinerary,
        bookings: d.bookings,
        generatedAt: d.generatedAt,
        expenses: [
          for (var i = 0; i < 150; i++)
            expense(
              i == 3 ? long : 'Expense number $i',
              100.0 + i,
              id: i + 1,
              category: ['Food', 'Transport', 'Shopping'][i % 3],
              paidBy: 1 + i % 3,
              shared: [1, 2, 3],
            ),
        ],
      );
      final bytes = await build(many, 'many.pdf');
      expect(countPdfPages(bytes), greaterThanOrEqualTo(6));
    });
  });

  group('report screen', () {
    late Directory dir;
    late Database db;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      TripReportScreen.buildInBackground = false;
    });

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('tripmate_report');
      db = await TripDatabase.openAt(join(dir.path, 'r.db'));
      TripDatabase.useDatabaseForTesting(db);
    });

    tearDown(() async {
      await db.close();
      dir.deleteSync(recursive: true);
    });

    testWidgets('generates from the database; share and save work', (
      tester,
    ) async {
      final actions = _FakeActions();
      late Trip trip;
      await tester.runAsync(() async {
        final id = await TripDatabase.instance.add(
          hunza.withPhoto('/missing/photo.jpg'), // file does not exist
        );
        trip = (await TripDatabase.instance.getTrips()).single;
        final a = await TripDatabase.instance.addParticipant(
          Participant(tripId: id, name: 'Ali'),
        );
        await TripDatabase.instance.addExpense(
          Expense(
            tripId: id,
            title: 'Hotel',
            amount: 30000,
            category: 'Accommodation',
            date: '2026-12-22',
            paidBy: a,
            sharedWith: [a],
          ),
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          home: TripReportScreen(trip: trip, actions: actions),
        ),
      );
      for (var i = 0; i < 20 && find.text('Preview').evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pump();
      }
      expect(
        find.text('TripMate_Hunza_Valley_Trip_Report.pdf'),
        findsOneWidget,
      );
      expect(find.text('Landscape picture'), findsOneWidget); // photo missing
      expect(find.text('1 with category totals'), findsOneWidget);

      await tester.tap(find.text('Share'));
      await tester.pump();
      expect(actions.shared, 'TripMate_Hunza_Valley_Trip_Report.pdf');
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(find.text('Report saved'), findsOneWidget);
      expect(looksLikePdf(actions.savedBytes!), isTrue);
    });

    // On a phone the PDF is built in a background isolate. Everything sent
    // there must be plain data; this runs that real path once.
    testWidgets('builds in a real background isolate', (tester) async {
      TripReportScreen.buildInBackground = true;
      addTearDown(() => TripReportScreen.buildInBackground = false);
      late Trip trip;
      await tester.runAsync(() async {
        await TripDatabase.instance.add(hunza);
        trip = (await TripDatabase.instance.getTrips()).single;
      });
      await tester.pumpWidget(MaterialApp(home: TripReportScreen(trip: trip)));
      for (
        var i = 0;
        i < 100 &&
            find.text('Preview').evaluate().isEmpty &&
            find.text('Try again').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      expect(find.text('Try again'), findsNothing);
      expect(find.text('Preview'), findsOneWidget);
    });
  });
}

class _FakeActions extends ReportActions {
  String? shared;
  Uint8List? savedBytes;

  @override
  Future<void> share(Uint8List bytes, String fileName) async =>
      shared = fileName;

  @override
  Future<bool> save(Uint8List bytes, String fileName) async {
    savedBytes = bytes;
    return true;
  }
}
