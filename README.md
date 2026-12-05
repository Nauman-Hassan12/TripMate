# TripMate

TripMate is a Flutter/Dart mobile app for planning trips and tracking trip expenses in PKR. All data is stored on the phone with SQLite (`sqflite`), so it works offline. No account, server or internet connection is needed.

## Features (implemented)

| Feature | What it does |
|---|---|
| Trips | Create, view, edit and delete trips with name, destination, start/end date (date pickers) and budget in PKR. The form validates required fields, the budget amount, and that the end date is not before the start date. Deleting asks for confirmation. |
| Itinerary | Add, edit and delete activities for a trip, with day, optional time (time picker), title and notes. Activities are grouped by day and sorted by day number ("Day 2" before "Day 10") and then by time. |
| Expenses | Add, edit and delete expenses with title, amount, category, date and notes. Shows the trip budget, total spent, remaining or over-budget amount, a progress bar and an over-budget warning. A zero budget is handled without dividing by zero. |
| People | Add, rename and remove the people sharing a trip's costs (opened from the Expenses screen). This is the first part of group expense splitting. |

All screens show loading, empty and error states, plus short messages after saving or deleting.

## Planned, not implemented yet

- Group splitting part 2: who paid each expense and who shares it
- Group splitting part 3: balances and a "who owes whom" summary
- Packing checklist
- Bookings and saved travel information
- Fuel cost estimator (optional)
- Trip summary with category breakdown

## Project structure

```
lib/
  main.dart                     App start and home screen (trip list)
  database/trip_database.dart   All SQLite code: schema, upgrades, queries
  models/                       Trip, ItineraryItem, Expense, Participant
  screens/                      One file per screen or form dialog
  utils/trip_helpers.dart       Validation and formatting (money, dates, times)
  widgets/feedback.dart         Shared confirm dialog and snackbar message
test/                           Unit, widget and database tests
```

Each form is a dialog that returns the validated object. The screen that opened the dialog then saves it to the database, so database code stays out of the forms.

## Database

- File: `tripmate.db`, schema version **4**
- Tables:
  - `trips` (id, name, destination, startDate, endDate, budget)
  - `itinerary` (id, tripId, day, time, title, notes)
  - `expenses` (id, tripId, title, amount, category, date, notes)
  - `participants` (id, tripId, name)
- Dates are stored as `yyyy-MM-dd` text and times as 24-hour `HH:mm` text. Older free-text values are still displayed as they were.
- Upgrades (`onUpgrade`) only add new tables, so existing data is kept: v1→v2 adds itinerary, v2→v3 adds expenses, v3→v4 adds participants.
- Deleting a trip deletes its itinerary, expenses and participants in one transaction.

## How to run

```
flutter pub get
flutter analyze
flutter test
flutter run        # on an Android phone or emulator
```

`sqflite` does not run in Chrome, so test the app on Android. The automated tests use `sqflite_common_ffi` (a dev dependency) to run real SQLite on a computer.

## Testing status

- `flutter analyze`: no issues. `flutter test`: 31 tests pass. They cover the validation rules, formatting, form dialogs, the v3→v4 database upgrade, participant storage, trip deletion clean-up, and screen layout at 360dp phone width.
- `flutter build apk --debug` succeeds.
- Still to do by hand on a real Android device: the full create/edit/delete flow, data surviving an app restart, and upgrading over an older installed version.

## Known limitations

- The itinerary "Day" is free text (e.g. "Day 1"); it is not linked to the trip's dates.
- `provider`, `fl_chart` and `url_launcher` are listed in `pubspec.yaml` but not used yet.
