import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/models/expense.dart';
import 'package:tripmate/models/participant.dart';
import 'package:tripmate/screens/expense_form_dialog.dart';
import 'package:tripmate/utils/split_input.dart';

const people = [
  Participant(id: 1, tripId: 1, name: 'Ali'),
  Participant(id: 2, tripId: 1, name: 'Sara'),
  Participant(id: 3, tripId: 1, name: 'Usman'),
];

Future<List<Object?>> open(WidgetTester tester, Widget dialog) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final results = <Object?>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async => results.add(
            await showDialog<Object>(context: context, builder: (_) => dialog),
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

Future<void> fill(WidgetTester tester, String amount) async {
  await tester.enterText(find.byType(TextFormField).at(0), 'Hotel');
  await tester.enterText(find.byType(TextFormField).at(1), amount);
  await tester.pump();
  await tester.tap(find.text('Not split'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Ali').last);
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder box(int id) => find.byKey(ValueKey('share-$id'));

/// A split-method segment ("Equal", "Amount", "%").
Finder segment(String label) => find.descendant(
  of: find.byType(SegmentedButton<SplitMethod>),
  matching: find.text(label),
);

void main() {
  group('split input rules', () {
    test('amounts: empty is 0, negative and letters are rejected', () {
      expect(parseShareAmount(''), 0);
      expect(parseShareAmount('1,500.50'), 150050);
      expect(parseShareAmount('-1'), isNull);
      expect(parseShareAmount('abc'), isNull);
      expect(validateShareAmount('abc'), 'Enter a valid amount');
      expect(validateShareAmount('-5'), 'Cannot be negative');
      expect(validateShareAmount('5'), isNull);
    });

    test('percentages: 0–100 with up to two decimals', () {
      expect(parsePercent('50'), 5000);
      expect(parsePercent('33.33%'), 3333);
      expect(parsePercent('101'), isNull);
      expect(parsePercent('-1'), isNull);
      expect(validatePercent('x'), 'Enter a percentage');
      expect(validatePercent('150'), 'Must be 0–100');
      expect(percentText(3333), '33.33');
      expect(percentText(3330), '33.3');
      expect(percentText(5000), '50');
    });

    test('allocation messages', () {
      expect(
        amountAllocationStatus(500000, ['2000', '1500', '1000']),
        'PKR 500 remaining to allocate.',
      );
      expect(
        amountAllocationStatus(500000, ['3000', '2200']),
        'Allocated amounts exceed the expense by PKR 200.',
      );
      expect(
        amountAllocationStatus(500000, ['2500', '2500']),
        'Fully allocated.',
      );
      expect(percentAllocationStatus(['50', '30']), 'Total allocated: 80%');
      expect(validateAllocation(SplitMethod.amount, 500000, ['5000']), isNull);
      expect(
        validateAllocation(SplitMethod.percent, 1, ['50', '30']),
        'Percentages must add up to 100% (now 80%).',
      );
      expect(validateAllocation(SplitMethod.percent, 1, ['50', '50']), isNull);
      expect(validateAllocation(SplitMethod.equal, 1, ['junk']), isNull);
    });

    test('starting values are an exact equal split', () {
      expect(equalAmountTexts(100000, [1, 2, 3]), {
        1: '333.34',
        2: '333.33',
        3: '333.33',
      });
      expect(equalPercentTexts([1, 2, 3]), {
        1: '33.34',
        2: '33.33',
        3: '33.33',
      });
    });
  });

  group('expense form split methods', () {
    testWidgets('equal is the default and works as before', (tester) async {
      final results = await open(
        tester,
        const ExpenseFormDialog(tripId: 1, people: people),
      );
      await fill(tester, '3000');
      expect(find.text('Shared equally by'), findsOneWidget);
      expect(find.text('PKR 1,000 each'), findsOneWidget);
      await tapVisible(tester, find.text('Save'));
      final e = results.single as Expense;
      expect(e.splitMethod, SplitMethod.equal);
      expect(e.sharedWith, [1, 2, 3]);
      expect(e.shareAmounts, isEmpty);
    });

    testWidgets('custom amounts: live remaining, blocked until exact', (
      tester,
    ) async {
      final results = await open(
        tester,
        const ExpenseFormDialog(tripId: 1, people: people),
      );
      await fill(tester, '5000');
      await tapVisible(tester, segment('Amount'));
      // Starts as an equal split that is already fully allocated.
      expect(find.text('Fully allocated.'), findsOneWidget);

      await tester.enterText(box(1), '2000');
      await tester.enterText(box(2), '1500');
      await tester.enterText(box(3), '1000');
      await tester.pump();
      expect(find.text('PKR 500 remaining to allocate.'), findsWidgets);
      await tapVisible(tester, find.text('Save'));
      expect(results, isEmpty); // not saved

      await tester.enterText(box(3), '1700');
      await tester.pump();
      expect(
        find.text('Allocated amounts exceed the expense by PKR 200.'),
        findsWidgets,
      );
      await tester.enterText(box(3), '-1');
      await tester.pump();
      await tapVisible(tester, find.text('Save'));
      expect(find.text('Cannot be negative'), findsOneWidget);
      expect(results, isEmpty);

      await tester.enterText(box(3), '1500');
      await tester.pump();
      expect(find.text('Fully allocated.'), findsOneWidget);
      await tapVisible(tester, find.text('Save'));
      final e = results.single as Expense;
      expect(e.splitMethod, SplitMethod.amount);
      expect(e.shareAmounts, {1: 200000, 2: 150000, 3: 150000});
    });

    testWidgets('percentages: must total 100%, shows each amount', (
      tester,
    ) async {
      final results = await open(
        tester,
        const ExpenseFormDialog(tripId: 1, people: people),
      );
      await fill(tester, '10000');
      await tapVisible(tester, segment('%'));
      expect(find.text('Total allocated: 100%'), findsOneWidget);

      await tester.enterText(box(1), '50');
      await tester.enterText(box(2), '30');
      await tester.enterText(box(3), '10');
      await tester.pump();
      expect(find.text('Total allocated: 90%'), findsOneWidget);
      await tapVisible(tester, find.text('Save'));
      expect(
        find.text('Percentages must add up to 100% (now 90%).'),
        findsOneWidget,
      );
      expect(results, isEmpty);

      await tester.enterText(box(3), '20');
      await tester.pump();
      expect(find.text('= PKR 5,000'), findsOneWidget);
      expect(find.text('= PKR 3,000'), findsOneWidget);
      expect(find.text('= PKR 2,000'), findsOneWidget);
      await tapVisible(tester, find.text('Save'));
      final e = results.single as Expense;
      expect(e.splitMethod, SplitMethod.percent);
      expect(e.sharePercents, {1: 50, 2: 30, 3: 20});
    });

    testWidgets('payer can be left out of the sharers', (tester) async {
      final results = await open(
        tester,
        const ExpenseFormDialog(tripId: 1, people: people),
      );
      await fill(tester, '1000');
      await tapVisible(tester, find.widgetWithText(FilterChip, 'Ali'));
      await tapVisible(tester, segment('Amount'));
      await tester.enterText(box(2), '600');
      await tester.enterText(box(3), '400');
      await tester.pump();
      expect(box(1), findsNothing); // Ali is not sharing
      await tapVisible(tester, find.text('Save'));
      final e = results.single as Expense;
      expect(e.paidBy, 1);
      expect(e.sharedWith, [2, 3]);
      expect(e.shareAmounts, {2: 60000, 3: 40000});
    });

    testWidgets('editing loads the saved method and values', (tester) async {
      final existing = Expense(
        id: 9,
        tripId: 1,
        title: 'Jeep',
        amount: 5000,
        category: 'Transport',
        date: '2026-12-22',
        paidBy: 2,
        sharedWith: [1, 2, 3],
        splitMethod: SplitMethod.percent,
        sharePercents: {1: 50, 2: 25, 3: 25},
        shareAmounts: {1: 250000, 2: 125000, 3: 125000},
      );
      final results = await open(
        tester,
        ExpenseFormDialog(tripId: 1, people: people, expense: existing),
      );
      expect(find.text('Total allocated: 100%'), findsOneWidget);
      expect(find.text('= PKR 2,500'), findsOneWidget);
      await tester.enterText(box(1), '40');
      await tester.enterText(box(2), '35');
      await tester.pump();
      await tapVisible(tester, find.text('Save'));
      final e = results.single as Expense;
      expect(e.id, 9);
      expect(e.sharePercents, {1: 40, 2: 35, 3: 25});
    });
  });
}
