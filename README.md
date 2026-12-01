# TripMate Milestone 4 — Expense Management

## Files
- `lib/models/expense.dart`
- `lib/database/trip_database.dart` (replacement; upgrades DB to version 3)
- `lib/screens/expenses_screen.dart`

## Installation
1. Back up/commit your working Milestone 3.
2. Copy these files into the matching locations in your TripMate project.
3. Keep your existing `main.dart`, `trip.dart`, `itinerary_item.dart`, and `itinerary_screen.dart`.
4. Add an Expenses navigation action from your trip card. Example (assuming your Trip model fields are `id`, `name`, and `budget`):

```dart
Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => ExpensesScreen(
      tripId: trip.id!,
      tripName: trip.name,
      tripBudget: trip.budget,
    ),
  ),
);
```

Add this import to the file containing the trip card:
```dart
import 'expenses_screen.dart';
```

5. Run `flutter pub get`, then `flutter run` on Android/iOS.

## Test
- Existing trips and itinerary items remain after database upgrade.
- Add, edit, and delete expenses.
- Check total spent and remaining budget.
- Restart the app and verify expenses persist.

Do not uninstall the app or clear its storage during the migration test.

## Compatibility note
This package assumes the Milestone 3 database API and Trip model fields shown above. It has not been compiled against your local project because the full current source was not provided. If your model fields or method names differ, share your project ZIP and I can align it precisely.
