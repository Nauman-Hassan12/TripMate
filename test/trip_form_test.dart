import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/screens/trip_form_dialog.dart';
import 'package:tripmate/utils/trip_helpers.dart';

/// Opens [TripFormDialog] from a button and records what it returns.
class _Harness extends StatefulWidget {
  final Trip? trip;
  const _Harness({this.trip});

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  Trip? result;
  bool closed = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ElevatedButton(
      onPressed: () async {
        final r = await showDialog<Trip>(
          context: context,
          builder: (_) => TripFormDialog(trip: widget.trip),
        );
        setState(() {
          result = r;
          closed = true;
        });
      },
      child: const Text('open'),
    ),
  );
}

Future<_HarnessState> _openForm(WidgetTester tester, {Trip? trip}) async {
  await tester.pumpWidget(MaterialApp(home: _Harness(trip: trip)));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return tester.state<_HarnessState>(find.byType(_Harness));
}

const murree = Trip(
  id: 1,
  name: 'Weekend',
  destination: 'Murree',
  startDate: '2026-12-10',
  endDate: '2026-12-12',
  budget: 25000,
);

void main() {
  group('Trip helpers', () {
    test('formatMoney adds thousands separators', () {
      expect(formatMoney(0), '0');
      expect(formatMoney(25000), '25,000');
      expect(formatMoney(1234567), '1,234,567');
    });

    test('stored dates round-trip and display nicely', () {
      final d = DateTime(2026, 12, 5);
      expect(toStorageDate(d), '2026-12-05');
      expect(parseStorageDate('2026-12-05'), d);
      expect(formatTripDate('2026-12-05'), '5 Dec 2026');
    });

    test('old free-text dates are shown unchanged', () {
      expect(parseStorageDate('Not set'), isNull);
      expect(parseStorageDate('next week'), isNull);
      expect(formatTripDate('Not set'), 'Not set');
    });

    test('budget validation', () {
      expect(validateBudget(''), 'Enter a budget');
      expect(validateBudget('abc'), 'Enter a valid number');
      expect(validateBudget('NaN'), 'Enter a valid number');
      expect(validateBudget('-5'), 'Budget cannot be negative');
      expect(validateBudget('0'), isNull);
      expect(validateBudget('25,000'), isNull);
      expect(parseAmount('25,000'), 25000);
    });

    test('itinerary days sort by number, not as text', () {
      final days = ['Day 10', 'Arrival', 'Day 2', 'day 1', 'Day 2'];
      days.sort(compareDayLabels);
      expect(days, ['day 1', 'Day 2', 'Day 2', 'Day 10', 'Arrival']);
    });

    test('expense amount must be a number above zero', () {
      expect(validateExpenseAmount(''), 'Enter an amount');
      expect(validateExpenseAmount('abc'), 'Enter a valid number');
      expect(validateExpenseAmount('0'), 'Amount must be greater than 0');
      expect(validateExpenseAmount('-20'), 'Amount must be greater than 0');
      expect(validateExpenseAmount('1,500'), isNull);
      expect(validateExpenseAmount('850.50'), isNull);
    });

    test('end date cannot be before start date', () {
      final start = DateTime(2026, 12, 10);
      expect(validateEndDate(start, null), 'Pick an end date');
      expect(
        validateEndDate(start, DateTime(2026, 12, 9)),
        'End date cannot be before start date',
      );
      expect(validateEndDate(start, start), isNull);
      expect(validateEndDate(start, DateTime(2026, 12, 11)), isNull);
    });
  });

  group('TripFormDialog', () {
    testWidgets('empty form shows errors and does not close', (tester) async {
      final harness = await _openForm(tester);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Enter a trip name'), findsOneWidget);
      expect(find.text('Enter a destination'), findsOneWidget);
      expect(find.text('Pick a start date'), findsOneWidget);
      expect(find.text('Pick an end date'), findsOneWidget);
      expect(find.text('Enter a budget'), findsOneWidget);
      expect(harness.closed, isFalse);
    });

    testWidgets('editing a trip keeps its values when saved', (tester) async {
      final harness = await _openForm(tester, trip: murree);
      expect(find.text('Edit trip'), findsOneWidget);
      expect(find.text('10 Dec 2026'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Weekend'),
        '  Long weekend ',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final saved = harness.result!;
      expect(saved.id, 1);
      expect(saved.name, 'Long weekend');
      expect(saved.destination, 'Murree');
      expect(saved.startDate, '2026-12-10');
      expect(saved.endDate, '2026-12-12');
      expect(saved.budget, 25000);
    });

    testWidgets('moving start date after end date is rejected', (tester) async {
      final harness = await _openForm(tester, trip: murree);

      await tester.tap(find.byKey(const Key('startDateField')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('20'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('20 Dec 2026'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('End date cannot be before start date'), findsOneWidget);
      expect(harness.closed, isFalse);
    });

    testWidgets('old trip with free-text dates must pick real dates', (
      tester,
    ) async {
      final harness = await _openForm(
        tester,
        trip: const Trip(
          id: 2,
          name: 'Old trip',
          destination: 'Lahore',
          startDate: 'Not set',
          endDate: 'Not set',
          budget: 1000,
        ),
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Pick a start date'), findsOneWidget);
      expect(harness.closed, isFalse);
    });

    testWidgets('cancel returns nothing', (tester) async {
      final harness = await _openForm(tester, trip: murree);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(harness.closed, isTrue);
      expect(harness.result, isNull);
    });
  });
}
