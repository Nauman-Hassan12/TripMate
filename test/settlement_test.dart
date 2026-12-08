import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/models/expense.dart';
import 'package:tripmate/models/participant.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/screens/balances_screen.dart';
import 'package:tripmate/screens/expenses_screen.dart';
import 'package:tripmate/utils/settlement.dart';

const ali = Participant(id: 1, tripId: 1, name: 'Ali');
const sara = Participant(id: 2, tripId: 1, name: 'Sara');
const usman = Participant(id: 3, tripId: 1, name: 'Usman');
const people = [ali, sara, usman];

Expense split(double amount, int paidBy, List<int> sharedWith) => Expense(
  tripId: 1,
  title: 'x',
  amount: amount,
  category: 'Other',
  date: '2026-12-20',
  paidBy: paidBy,
  sharedWith: sharedWith,
);

Map<String, int> nets(List<PersonBalance> b) => {
  for (final x in b) x.person.name: x.net,
};

void main() {
  group('computeBalances', () {
    test('example: hotel and dinner', () {
      final b = computeBalances(people, [
        split(3000, 1, [1, 2, 3]), // Ali pays hotel for all three
        split(600, 2, [2, 3]), // Sara pays dinner for Sara and Usman
      ]);
      expect(
        {for (final x in b) x.person.name: x.paid},
        {'Ali': 300000, 'Sara': 60000, 'Usman': 0},
      );
      expect(
        {for (final x in b) x.person.name: x.share},
        {'Ali': 100000, 'Sara': 130000, 'Usman': 130000},
      );
      expect(nets(b), {'Ali': 200000, 'Sara': -70000, 'Usman': -130000});
    });

    test('uneven amounts: leftover paisa are shared out exactly', () {
      final b = computeBalances(people, [
        split(1000, 1, [1, 2, 3]),
      ]);
      expect(b.map((x) => x.share), [33334, 33333, 33333]);
      expect(b.fold<int>(0, (s, x) => s + x.share), 100000);
    });

    test('paying only for someone else', () {
      final b = computeBalances(people, [
        split(500, 1, [2]),
      ]);
      expect(nets(b), {'Ali': 50000, 'Sara': -50000, 'Usman': 0});
    });

    test('unsplit expenses are ignored', () {
      final b = computeBalances(people, [
        Expense(
          tripId: 1,
          title: 'Snacks',
          amount: 999,
          category: 'Food',
          date: '2026-12-20',
        ),
      ]);
      expect(nets(b), {'Ali': 0, 'Sara': 0, 'Usman': 0});
      expect(settleUp(b), isEmpty);
    });
  });

  group('settleUp', () {
    test('example: who pays whom', () {
      final t = settleUp(
        computeBalances(people, [
          split(3000, 1, [1, 2, 3]),
          split(600, 2, [2, 3]),
        ]),
      );
      expect(t.map((x) => '${x.from.name}->${x.to.name}:${x.amount}'), [
        'Usman->Ali:130000',
        'Sara->Ali:70000',
      ]);
    });

    test('already even means no payments', () {
      final t = settleUp(
        computeBalances(people, [
          split(900, 1, [1, 2, 3]),
          split(900, 2, [1, 2, 3]),
          split(900, 3, [1, 2, 3]),
        ]),
      );
      expect(t, isEmpty);
    });

    test('equal debts are listed in a fixed order', () {
      // Ali pays 900 for all three: Sara and Usman each owe exactly 300.
      final t = settleUp(
        computeBalances(people, [
          split(900, 1, [1, 2, 3]),
        ]),
      );
      expect(t.map((x) => '${x.from.name}->${x.to.name}:${x.amount}'), [
        'Sara->Ali:30000',
        'Usman->Ali:30000',
      ]);
    });

    test('200 random trips: totals balance and payments settle everyone', () {
      final rng = Random(42); // fixed seed, so the test is repeatable
      for (var trip = 0; trip < 200; trip++) {
        final n = 2 + rng.nextInt(6);
        final group = [
          for (var i = 1; i <= n; i++)
            Participant(id: i, tripId: 1, name: 'P$i'),
        ];
        final expenses = [
          for (var k = 0; k < rng.nextInt(12); k++)
            split(
              (1 + rng.nextInt(2000000)) / 100, // PKR 0.01 to 20,000
              1 + rng.nextInt(n),
              [
                for (var i = 1; i <= n; i++)
                  if (rng.nextBool()) i,
              ].ifEmpty([1 + rng.nextInt(n)]),
            ),
        ];

        final balances = computeBalances(group, expenses);
        expect(balances.fold<int>(0, (s, b) => s + b.net), 0);

        final transfers = settleUp(balances);
        expect(transfers.length, lessThanOrEqualTo(n - 1));
        final after = {for (final b in balances) b.person.id: b.net};
        for (final t in transfers) {
          expect(t.amount, greaterThan(0));
          after[t.from.id] = after[t.from.id]! + t.amount;
          after[t.to.id] = after[t.to.id]! - t.amount;
        }
        expect(after.values.every((v) => v == 0), isTrue, reason: 'trip $trip');
      }
    });
  });

  group('Screens', () {
    late Directory dir;
    late Database db;
    late int tripId;
    final tripDb = TripDatabase.instance;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('tripmate_bal');
      db = await TripDatabase.openAt(join(dir.path, 'b.db'));
      TripDatabase.useDatabaseForTesting(db);
      tripId = await tripDb.add(
        const Trip(
          name: 'Naran',
          destination: 'Naran Kaghan',
          startDate: '2026-12-20',
          endDate: '2026-12-23',
          budget: 50000,
        ),
      );
    });

    tearDown(() async {
      await db.close();
      dir.deleteSync(recursive: true);
    });

    void phoneSize(WidgetTester tester) {
      tester.view.physicalSize = const Size(360, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
    }

    Future<List<int>> addPeople(WidgetTester tester) async =>
        (await tester.runAsync(() async {
          final ids = <int>[];
          for (final name in ['Ali', 'Sara', 'Usman']) {
            ids.add(
              await tripDb.addParticipant(
                Participant(tripId: tripId, name: name),
              ),
            );
          }
          return ids;
        }))!;

    testWidgets('balances screen shows payments and each balance', (
      tester,
    ) async {
      phoneSize(tester);
      final ids = await addPeople(tester);
      await tester.runAsync(() async {
        await tripDb.addExpense(
          Expense(
            tripId: tripId,
            title: 'Hotel',
            amount: 3000,
            category: 'Accommodation',
            date: '2026-12-20',
            paidBy: ids[0],
            sharedWith: ids,
          ),
        );
        await tripDb.addExpense(
          Expense(
            tripId: tripId,
            title: 'Dinner',
            amount: 600,
            category: 'Food',
            date: '2026-12-20',
            paidBy: ids[1],
            sharedWith: [ids[1], ids[2]],
          ),
        );
        await tripDb.addExpense(
          Expense(
            tripId: tripId,
            title: 'Chips',
            amount: 100,
            category: 'Food',
            date: '2026-12-20',
          ),
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          home: BalancesScreen(tripId: tripId, tripName: 'Naran'),
        ),
      );
      await settle(tester);

      expect(find.text('Group spending: PKR 3,600'), findsOneWidget);
      expect(
        find.text('2 split expenses · 1 not split (not included)'),
        findsOneWidget,
      );
      expect(find.textContaining('Usman pays Ali'), findsOneWidget);
      expect(find.textContaining('Sara pays Ali'), findsOneWidget);
      expect(find.text('PKR 1,300'), findsOneWidget);
      expect(find.text('PKR 700'), findsOneWidget);
      expect(find.text('Gets back PKR 2,000'), findsOneWidget);
      expect(find.text('Owes PKR 700'), findsOneWidget);
      expect(find.text('Owes PKR 1,300'), findsOneWidget);
      expect(tester.takeException(), isNull); // no overflow at 360dp
    });

    testWidgets('no people shows guidance', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: BalancesScreen(tripId: tripId, tripName: 'Naran'),
        ),
      );
      await settle(tester);
      expect(find.textContaining('No people on this trip yet'), findsOneWidget);
    });

    testWidgets('people but nothing split yet', (tester) async {
      await addPeople(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: BalancesScreen(tripId: tripId, tripName: 'Naran'),
        ),
      );
      await settle(tester);
      expect(find.text('No split expenses yet'), findsOneWidget);
      expect(find.text('Settled'), findsNWidgets(3));
    });

    testWidgets('expenses screen shows the group card only with people', (
      tester,
    ) async {
      phoneSize(tester);
      Widget screen() => MaterialApp(
        home: ExpensesScreen(
          tripId: tripId,
          tripName: 'Naran',
          tripBudget: 50000,
        ),
      );
      await tester.pumpWidget(screen());
      await settle(tester);
      expect(find.text('Group split'), findsNothing);

      await addPeople(tester);
      await tester.pumpWidget(Container());
      await tester.pumpWidget(screen());
      await settle(tester);
      expect(find.text('Group split'), findsOneWidget);
      expect(find.text('3 people · 0 split expenses'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

extension<T> on List<T> {
  List<T> ifEmpty(List<T> fallback) => this.isEmpty ? fallback : this;
}
