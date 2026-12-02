# TripMate — Current Project Review (Milestone 4)

## What this project is
TripMate is a Flutter/Dart travel-planning and expense-tracking app. It uses SQLite (`sqflite`) for local persistence and is intended to work offline on supported mobile platforms.

## What is implemented in this archive
1. **Trip management (Milestone 2):** create, view, edit, and delete trips; each trip stores name, destination, start/end dates, and budget.
2. **Itinerary (Milestone 3):** add, edit, view, and delete activities attached to a trip, with day, optional time, title, and notes.
3. **Expense management (Milestone 4):** add, edit, view, and delete expenses attached to a trip; each expense stores title, amount in PKR, category, date, and optional notes. The screen calculates total spent, remaining budget, progress, and over-budget warning.
4. **Navigation:** each trip card now opens both its itinerary and expense screens.

## Database and migration
- Database file: `tripmate.db`
- Schema version: **3**
- `trips` table: trip details and budget.
- `itinerary` table: activities linked by `tripId`.
- `expenses` table: expense entries linked by `tripId`.
- Upgrade path: version 1 creates itinerary; version 2-to-3 adds expenses. Existing trip/itinerary rows are intended to be preserved.
- Deleting a trip explicitly deletes its itinerary and expense rows first.

## Audit findings and changes made
- Integrated the Expenses screen into the trip-card UI; previously it existed in the archive but was not reachable from the main screen.
- Replaced the default Flutter counter test, which referenced `MyApp` (not defined by this project), with model serialization tests for Trip, ItineraryItem, and Expense.
- Removed generated/cache and local Git data from the deliverable ZIP (`.dart_tool`, `build`, `.git`) to reduce size and avoid including machine-specific state.
- Retained the project’s platform folders and dependencies.

## Verification status — important
I inspected the uploaded archive and checked source consistency, database schema/migration logic, navigation, and the stale test reference. **I could not run `flutter analyze`, `flutter test`, or a device build in this environment because the Flutter/Dart SDK is not available here.** Therefore this is a source-level review, not a claim of a successful compile or runtime test.

After extracting:
1. Open the `TripMate` folder in VS Code.
2. Run `flutter pub get`.
3. Run `flutter analyze`.
4. Run `flutter test`.
5. Run on an Android emulator or physical Android device (`flutter run`). Plain `sqflite` does not run in Chrome; do not use Chrome to validate database functionality.
6. Test: create trip → add itinerary → add/edit/delete expense → restart app and confirm data persists → delete trip and confirm related entries are gone.

## Known limitations / next work
- Input validation is still basic. Trip dates are currently plain text, and start/end ordering is not enforced.
- No group expense splitting or “who owes whom” calculation yet.
- No packing checklist, saved bookings, fuel estimator, reminders, maps integration, or trip report yet.
- The current archive does not prove those features exist; they remain future milestones.

## Suggested remaining milestones
5. **Group expense splitting:** participants, payer, split method, balances, and settlement summary.
6. **Packing checklist:** trip-specific items with checked/unchecked state.
7. **Bookings and saved places:** store confirmation details and notes locally.
8. **Trip dashboard polish:** totals and category breakdown; charts only if time permits.
9. **Validation and reliability:** date pickers, form validation, loading/error states, database tests, accessibility, and UI polish.
10. **Final QA and presentation:** screenshots, README/proposal alignment, demo script, and final APK/build.

## Before replacing your local project
Make a Git commit or copy the folder first. This ZIP is a reviewed, cleaned version of the uploaded archive, not a substitute for keeping your own backup.
