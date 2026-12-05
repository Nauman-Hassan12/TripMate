import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/models/trip.dart';
import 'package:tripmate/models/itinerary_item.dart';
import 'package:tripmate/models/expense.dart';

void main() {
  group('Trip model', () {
    test('serializes and restores trip values', () {
      final trip = Trip(
        id: 7,
        name: 'Weekend',
        destination: 'Murree',
        startDate: '2026-12-10',
        endDate: '2026-12-12',
        budget: 25000,
      );
      final restored = Trip.fromMap(trip.toMap());
      expect(restored.id, 7);
      expect(restored.destination, 'Murree');
      expect(restored.budget, 25000);
    });
  });

  group('Itinerary and expense models', () {
    test('serializes itinerary item', () {
      final item = ItineraryItem(
        id: 2,
        tripId: 7,
        day: 'Day 1',
        time: '10:00',
        title: 'Visit',
        notes: 'Museum',
      );
      expect(ItineraryItem.fromMap(item.toMap()).title, 'Visit');
    });

    test('serializes expense and converts numeric amount to double', () {
      final expense = Expense(
        id: 3,
        tripId: 7,
        title: 'Lunch',
        amount: 850,
        category: 'Food',
        date: '2026-12-10',
      );
      final restored = Expense.fromMap(expense.toMap());
      expect(restored.amount, 850.0);
      expect(restored.notes, '');
    });
  });
}
