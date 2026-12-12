import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tripmate/database/trip_database.dart';
import 'package:tripmate/models/expense.dart';
import 'package:tripmate/models/participant.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/utils/settlement.dart';

import 'old_schemas.dart';

const ali = Participant(id: 1, tripId: 1, name: 'Ali');
const sara = Participant(id: 2, tripId: 1, name: 'Sara');
const usman = Participant(id: 3, tripId: 1, name: 'Usman');
const ahmed = Participant(id: 4, tripId: 1, name: 'Ahmed');

Expense expense(
  double amount,
  int paidBy,
  List<int> sharedWith, {
  SplitMethod method = SplitMethod.equal,
  Map<int, int> amounts = const {},
  Map<int, double> percents = const {},
  int tripId = 1,
}) => Expense(
  tripId: tripId,
  title: 'x',
  amount: amount,
  category: 'Other',
  date: '2026-12-20',
  paidBy: paidBy,
  sharedWith: sharedWith,
  splitMethod: method,
  shareAmounts: amounts,
  sharePercents: percents,
);

Map<String, int> nets(List<PersonBalance> b) => {
  for (final x in b) x.person.name: x.net,
};

int sum(Iterable<int> values) => values.fold(0, (a, b) => a + b);

void main() {
  group('share maths', () {
    test('equal split: PKR 3,000 between three is 1,000 each', () {
      expect(equalShares(300000, [1, 2, 3]), {1: 100000, 2: 100000, 3: 100000});
    });

    test('equal split: leftover paisa go to the first people', () {
      expect(equalShares(100000, [1, 2, 3]), {1: 33334, 2: 33333, 3: 33333});
    });

    test('percentage split: 50/30/20 of PKR 10,000', () {
      expect(percentShares(1000000, [1, 2, 3], {1: 50, 2: 30, 3: 20}), {
        1: 500000,
        2: 300000,
        3: 200000,
      });
    });

    test('percentage split: rounding always adds up exactly', () {
      final parts = percentShares(
        100000,
        [1, 2, 3],
        {1: 33.33, 2: 33.33, 3: 33.34},
      );
      expect(sum(parts.values), 100000);
      expect(parts, {1: 33330, 2: 33330, 3: 33340});

      // PKR 0.01 split 50/50: the single paisa goes to the first person.
      expect(percentShares(1, [1, 2], {1: 50, 2: 50}), {1: 1, 2: 0});
    });

    test('percentage split: random totals always add up exactly', () {
      final random = Random(7);
      for (var run = 0; run < 500; run++) {
        final n = 1 + random.nextInt(6);
        final ids = List.generate(n, (i) => i + 1);
        // Random hundredths of a percent that add up to exactly 100%.
        final cuts = List.generate(n - 1, (_) => random.nextInt(10001))..sort();
        final points = [0, ...cuts, 10000];
        final percents = {
          for (var i = 0; i < n; i++) ids[i]: (points[i + 1] - points[i]) / 100,
        };
        final total = random.nextInt(10000000);
        final parts = percentShares(total, ids, percents);
        expect(sum(parts.values), total);
        expect(parts.values.every((p) => p >= 0), isTrue);
      }
    });

    test('custom amounts are used as typed', () {
      final e = expense(
        5000,
        1,
        [1, 2, 3, 4],
        method: SplitMethod.amount,
        amounts: {1: 200000, 2: 150000, 3: 100000, 4: 50000},
      );
      expect(expenseShares(e), {1: 200000, 2: 150000, 3: 100000, 4: 50000});
    });

    test('broken saved amounts fall back to an equal split', () {
      // Adds up to PKR 4,000, not 5,000.
      final wrongTotal = expense(
        5000,
        1,
        [1, 2],
        method: SplitMethod.amount,
        amounts: {1: 200000, 2: 200000},
      );
      expect(expenseShares(wrongTotal), {1: 250000, 2: 250000});
      final missingPercent = expense(
        100,
        1,
        [1, 2],
        method: SplitMethod.percent,
        percents: {1: 100},
      );
      expect(expenseShares(missingPercent), {1: 5000, 2: 5000});
    });
  });

  group('balances with unequal splits', () {
    test('example: Ali pays 5,000; shares 2,000 / 2,000 / 1,000', () {
      final b = computeBalances(
        [ali, sara, usman],
        [
          expense(
            5000,
            1,
            [1, 2, 3],
            method: SplitMethod.amount,
            amounts: {1: 200000, 2: 200000, 3: 100000},
          ),
        ],
      );
      expect(nets(b), {'Ali': 300000, 'Sara': -200000, 'Usman': -100000});
      final t = settleUp(b);
      expect(t.map((x) => '${x.from.name}>${x.to.name}:${x.amount}'), [
        'Sara>Ali:200000',
        'Usman>Ali:100000',
      ]);
    });

    test('payer not among the sharers is not charged anything', () {
      final b = computeBalances(
        [ali, sara, usman],
        [
          expense(
            1000,
            1,
            [2, 3],
            method: SplitMethod.percent,
            percents: {2: 70, 3: 30},
          ),
        ],
      );
      expect(nets(b), {'Ali': 100000, 'Sara': -70000, 'Usman': -30000});
    });

    test('200 random trips with mixed methods always balance', () {
      final random = Random(42);
      final people = [ali, sara, usman, ahmed];
      for (var run = 0; run < 200; run++) {
        final expenses = <Expense>[];
        for (var k = 0; k < 1 + random.nextInt(8); k++) {
          final sharers = [
            for (final p in people)
              if (random.nextBool()) p.id!,
          ];
          if (sharers.isEmpty) sharers.add(1);
          final total = 1 + random.nextInt(5000000); // paisa
          final method = SplitMethod.values[random.nextInt(3)];
          final amounts = <int, int>{};
          final percents = <int, double>{};
          if (method == SplitMethod.amount) {
            var left = total;
            for (final id in sharers) {
              final part = id == sharers.last ? left : random.nextInt(left + 1);
              amounts[id] = part;
              left -= part;
            }
          } else if (method == SplitMethod.percent) {
            var left = 10000;
            for (final id in sharers) {
              final bp = id == sharers.last ? left : random.nextInt(left + 1);
              percents[id] = bp / 100;
              left -= bp;
            }
          }
          expenses.add(
            expense(
              total / 100,
              people[random.nextInt(4)].id!,
              sharers,
              method: method,
              amounts: amounts,
              percents: percents,
            ),
          );
        }
        final balances = computeBalances(people, expenses);
        expect(sum(balances.map((b) => b.net)), 0);
        final totalPaid = sum(expenses.map((e) => toPaisa(e.amount)));
        expect(sum(balances.map((b) => b.share)), totalPaid);
        // Applying the payments settles everyone exactly.
        final left = {for (final b in balances) b.person.id: b.net};
        final transfers = settleUp(balances);
        for (final t in transfers) {
          left[t.from.id] = left[t.from.id]! + t.amount;
          left[t.to.id] = left[t.to.id]! - t.amount;
        }
        expect(left.values.every((v) => v == 0), isTrue);
        expect(transfers.length, lessThan(people.length));
      }
    });
  });

  group('database (v9)', () {
    late Directory dir;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });
    setUp(() => dir = Directory.systemTemp.createTempSync('tripmate_v9'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('v8 upgrades to v9: old shares get exact equal amounts', () async {
      final path = join(dir.path, 'v8.db');
      final old = await createOldDatabase(path, 8);
      await old.insert('trips', {
        'name': 'Hunza',
        'destination': 'Hunza',
        'startDate': '2026-12-22',
        'endDate': '2026-12-26',
        'budget': 80000,
      });
      for (final n in ['Ali', 'Sara', 'Usman']) {
        await old.insert('participants', {'tripId': 1, 'name': n});
      }
      await old.insert('expenses', {
        'tripId': 1,
        'title': 'Dinner',
        'amount': 1000,
        'category': 'Food',
        'date': '2026-12-22',
        'notes': '',
        'paidBy': 1,
      });
      for (final p in [1, 2, 3]) {
        await old.insert('expense_shares', {
          'expenseId': 1,
          'participantId': p,
        });
      }
      await old.insert('expenses', {
        'tripId': 1,
        'title': 'Snacks (not split)',
        'amount': 200,
        'category': 'Food',
        'date': '2026-12-22',
        'notes': '',
      });
      await old.close();

      final db = await TripDatabase.openAt(path);
      expect(await db.getVersion(), TripDatabase.schemaVersion);
      final shares = await db.query('expense_shares', orderBy: 'participantId');
      expect(shares.map((r) => r['amount']), [33334, 33333, 33333]);
      expect(shares.map((r) => r['percent']), [null, null, null]);
      final methods = await db.query('expenses', columns: ['splitMethod']);
      expect(methods.map((r) => r['splitMethod']), ['equal', 'equal']);

      TripDatabase.useDatabaseForTesting(db);
      final loaded = await TripDatabase.instance.getExpenses(1);
      final dinner = loaded.firstWhere((e) => e.title == 'Dinner');
      expect(dinner.splitMethod, SplitMethod.equal);
      expect(dinner.sharedWith, [1, 2, 3]);
      final people = await TripDatabase.instance.getParticipants(1);
      expect(nets(computeBalances(people, loaded)), {
        'Ali': 66666,
        'Sara': -33333,
        'Usman': -33333,
      });
      await db.close();
    });

    test('fresh and upgraded databases have the same tables', () async {
      final oldPath = join(dir.path, 'old.db');
      await (await createOldDatabase(oldPath, 8)).close();
      final upgraded = await TripDatabase.openAt(oldPath);
      final fresh = await TripDatabase.openAt(join(dir.path, 'fresh.db'));
      expect(await describeSchema(upgraded), await describeSchema(fresh));
      await upgraded.close();
      await fresh.close();
    });

    test('custom and percentage splits are saved, loaded and edited', () async {
      final db = await TripDatabase.openAt(join(dir.path, 'split.db'));
      TripDatabase.useDatabaseForTesting(db);
      final store = TripDatabase.instance;
      final tripId = await store.add(
        const Trip(
          name: 'T',
          destination: 'D',
          startDate: '2026-12-22',
          endDate: '2026-12-24',
          budget: 0,
        ),
      );
      final ids = [
        for (final n in ['Ali', 'Sara', 'Usman'])
          await store.addParticipant(Participant(tripId: tripId, name: n)),
      ];
      final customId = await store.addExpense(
        expense(
          5000,
          ids[0],
          ids,
          tripId: tripId,
          method: SplitMethod.amount,
          amounts: {ids[0]: 200000, ids[1]: 200000, ids[2]: 100000},
        ),
      );
      await store.addExpense(
        expense(
          1000,
          ids[1],
          ids,
          tripId: tripId,
          method: SplitMethod.percent,
          percents: {ids[0]: 33.33, ids[1]: 33.33, ids[2]: 33.34},
        ),
      );

      var loaded = await store.getExpenses(tripId);
      final custom = loaded.firstWhere((e) => e.id == customId);
      final percent = loaded.firstWhere((e) => e.id != customId);
      expect(custom.splitMethod, SplitMethod.amount);
      expect(custom.shareAmounts, {
        ids[0]: 200000,
        ids[1]: 200000,
        ids[2]: 100000,
      });
      expect(percent.splitMethod, SplitMethod.percent);
      expect(percent.sharePercents, {
        ids[0]: 33.33,
        ids[1]: 33.33,
        ids[2]: 33.34,
      });
      // The amounts worked out from the percentages are stored too.
      expect(percent.shareAmounts, {
        ids[0]: 33330,
        ids[1]: 33330,
        ids[2]: 33340,
      });

      // Editing the custom split into an equal split for two people.
      await store.updateExpense(
        expense(5000, ids[0], [
          ids[0],
          ids[1],
        ], tripId: tripId).copyWithId(customId),
      );
      loaded = await store.getExpenses(tripId);
      final edited = loaded.firstWhere((e) => e.id == customId);
      expect(edited.splitMethod, SplitMethod.equal);
      expect(edited.shareAmounts, {ids[0]: 250000, ids[1]: 250000});
      expect(edited.sharePercents, isEmpty);

      // Deleting removes its shares as well.
      await store.deleteExpense(customId);
      final orphans = await db.rawQuery(
        'SELECT COUNT(*) AS n FROM expense_shares WHERE expenseId = ?',
        [customId],
      );
      expect(orphans.single['n'], 0);
      await db.close();
    });

    test('the database rejects an unknown split method', () async {
      final db = await TripDatabase.openAt(join(dir.path, 'check.db'));
      expect(
        () => db.insert('expenses', {
          'tripId': 1,
          'title': 'x',
          'amount': 1,
          'category': 'Food',
          'date': '2026-12-22',
          'notes': '',
          'splitMethod': 'random',
        }),
        throwsA(isA<DatabaseException>()),
      );
      await db.close();
    });
  });
}

extension on Expense {
  Expense copyWithId(int id) => Expense(
    id: id,
    tripId: tripId,
    title: title,
    amount: amount,
    category: category,
    date: date,
    notes: notes,
    paidBy: paidBy,
    sharedWith: sharedWith,
    splitMethod: splitMethod,
    shareAmounts: shareAmounts,
    sharePercents: sharePercents,
  );
}
