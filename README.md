# TripMate

TripMate is a Flutter/Dart mobile app for planning trips and tracking trip expenses in PKR. All data is stored on the phone with SQLite (`sqflite`), so it works offline. No account, server or internet connection is needed.

## Features (implemented)

| Feature | What it does |
|---|---|
| Trips | Create, view, edit and delete trips with name, destination, start/end date (date pickers) and budget in PKR. The form validates required fields, the budget amount, and that the end date is not before the start date. Deleting asks for confirmation. |
| Itinerary (calendar) | Activities have a real date (picked from the trip's dates), optional start and end time, location and notes. A date strip shows every trip day ("Tue 22"), and each day is headed "Tuesday, 22 December – Day 1". Activities from older versions ("Day 3") are moved to the matching date; any that fall outside the trip appear under "Not scheduled". When a trip's dates change, activities outside the new dates are listed and unscheduled only after you confirm. |
| Expenses | Add, edit and delete expenses with title, amount, category, date and notes. Shows the trip budget, total spent, remaining or over-budget amount, a progress bar and an over-budget warning. A zero budget is handled without dividing by zero. |
| People | Add, rename and remove the people sharing a trip's costs (opened from the Expenses screen). A person cannot be removed while an expense still uses them. |
| Split expenses | When adding an expense you can choose who paid it and who shares it, and how: **Equal**, **Amount** (custom PKR per person) or **%** (percentages). The form shows live status ("PKR 500 remaining to allocate.", "Total allocated: 80%") and will not save until the amounts add up exactly or the percentages reach 100%. The list shows "Paid by Ali · shared by 3" or "· custom amounts for 3". Expenses can also stay "Not split". |
| Balances | A "Group split" card on the Expenses screen opens the balances screen. It shows what each person paid, their fair share, and whether they owe money or get money back, plus a short "Usman pays Ali PKR 1,300" list that settles everyone. |
| Packing checklist | Opened from the "Packing" button on each trip. Add, edit and remove items in categories (Clothes, Toiletries, Documents, Electronics, Medicine, Other) and tick them off as you pack. Shows "X of Y packed" with a progress bar. "Add common items" fills in a starter list without adding duplicates, and "Untick all" resets the list for the trip home. |
| Bookings | Opened from the trip's menu (⋮ → Bookings). Save hotel, bus, flight, train, car and other bookings with a reference/seat number, optional date and time, and notes (address, phone number). Listed in date order, with undated bookings last. The reference can be copied with one tap. |
| Trip overview (summary) | Tap a trip card to open it. Shows the dates and trip length ("5 days"), budget, spent, remaining or over budget, budget per day and average spending per day, spending by category (amount, percentage and bar, largest first), and a link to every section with live counts: activities, expenses, people, "3 of 10 packed", bookings (with the first dated one) and the fuel estimator. Counts refresh when you come back from a section. |
| Search and filters | Expenses: a search box (title and notes) plus a filter sheet for category, date (Today / This week / This month / Custom range), minimum and maximum amount, paid by and split method. Bookings: search plus type and date filters. Itinerary: search plus date and time filters; tapping a result jumps to that activity. Active filters show as removable chips, results show "2 of 5 expenses · PKR 30,100" or "No matching expenses found.", and the query is parameterised SQL. |
| Trip report (PDF) | Trip overview → **Generate Trip Report** (or the PDF button). Builds an A4 PDF in the background with a cover, trip overview, budget summary, expense table, group balances and settle-up, itinerary by date, bookings and a final summary, with page numbers on every page. Preview it, **Share** it (WhatsApp, email…) or **Save** it to a chosen folder. File name: `TripMate_<Trip_name>_Trip_Report.pdf`. |
| Backup and restore | Home → Settings (gear icon) → **Data management**. **Create backup** makes `TripMate_Backup_yyyy-MM-dd.zip` with all data (JSON) and trip photos, then shares or saves it. **Restore backup** picks a ZIP, checks it thoroughly first (format, versions, columns, values, links between rows, photos), shows what it contains and the warning *"Restoring this backup may replace your existing TripMate data…"*, and only then replaces the data in one transaction. If anything fails, the old data stays. The last backup's date, size and contents are shown. |
| Fuel estimator | Opened from the trip's menu (⋮ → Fuel estimator). Enter the one-way distance, car mileage (km per litre) and fuel price; it shows total distance, litres, cost and cost per person, updating as you type. "Round trip" doubles the distance. "Save as expense" adds the cost to the trip's expenses under Transport. |

## Look and feel

- **Landscape pictures:** every trip gets its own mountain-and-lake scene, painted in code (`widgets/landscape_scene.dart`). It needs no image files or internet, and the same trip always gets the same picture.
- **Trip photos:** when creating or editing a trip, "Choose photo" opens the gallery, and the photo replaces the landscape on the card and overview. "Use landscape" switches back. The photo is copied into the app's private folder (`utils/photo_store.dart`), so deleting it from the gallery does not break the trip. Replacing a photo or deleting the trip removes the old copy. If the file ever goes missing, the landscape is shown instead.
- **Trip status:** each card shows a label such as "In 12 days", "Starts tomorrow", "Day 2 of 4" or "Finished", plus the trip length. The home header shows the current or next trip.
- **Home order:** trips happening now come first, then upcoming trips (soonest first), then finished ones.
- **Animations:**
  - The trip picture grows from the card into the overview.
  - Lists fade and slide in.
  - Screens cross-fade between loading and content.
  - Progress bars glide.
  - Packed items get crossed out smoothly.

  Every animation plays once and then stops (`widgets/animations.dart`).
- **Sideways phones and tablets:** trip cards and the overview switch to two columns, and the headers get shorter.

All screens show loading, empty and error states, plus short messages after saving or deleting.

## How balances are calculated

- Amounts are worked out in paisa (whole numbers), so shares always add up exactly. For example, PKR 1,000 split 3 ways is 333.34 + 333.33 + 333.33.
- Custom amounts are stored per person and must add up to the expense exactly. Percentages are stored as entered and turned into paisa with the largest-remainder method, so 33.33% + 33.33% + 33.34% of PKR 1,000 still adds up to exactly PKR 1,000.
- For each split expense, the payer is credited the full amount and each sharer is charged their share. Net = paid − share. A positive net means others owe that person; a negative net means they owe others.
- Settle up: repeatedly, the person who owes the most pays the person who is owed the most, as much as possible. This takes at most (people − 1) payments.
- Expenses that are "Not split" are not included in balances.

## Project structure

```
lib/
  main.dart                     App start and home screen (trip list)
  database/trip_database.dart   All SQLite code: schema, upgrades, queries
  models/                       Trip, ItineraryItem, Expense, Participant, PackingItem, Booking
  screens/                      One file per screen or form dialog
  utils/trip_helpers.dart       Validation and formatting (money, dates, times)
  utils/settlement.dart         Group split maths: balances and who pays whom
  utils/fuel.dart               Fuel estimate maths and its validation
  utils/trip_summary.dart       Trip length, status, home order, totals and category breakdown
  utils/photo_store.dart        Copies trip photos into the app folder and removes old ones
  utils/split_input.dart        Parsing, validation and live status for unequal splits
  utils/itinerary_dates.dart    Trip days, legacy "Day N" mapping, day headings, sorting
  utils/trip_report.dart        Builds the PDF trip report
  utils/backup_service.dart     Creates, checks and restores backup ZIP files
  widgets/                      Landscape painting, trip picture, animations, dialogs
test/                           Unit, widget and database tests
```

Each form is a dialog that returns the validated object. The screen that opened the dialog then saves it to the database, so database code stays out of the forms.

## Database

- File: `tripmate.db`, schema version **11**
- Tables:
  - `trips` (id, name, destination, startDate, endDate, budget, photoPath): photoPath is NULL when the trip uses the painted landscape
  - `itinerary` (id, tripId, day, time, title, notes, date, endTime, location): `date` is empty when the activity is not scheduled
  - `expenses` (id, tripId, title, amount, category, date, notes, paidBy, splitMethod): splitMethod is `equal`, `amount` or `percent`
  - `participants` (id, tripId, name)
  - `expense_shares` (expenseId, participantId, amount, percent): who shares each split expense, their share in paisa, and the percentage when split by %
  - `packing_items` (id, tripId, name, category, packed): `packed` is 0 or 1, because SQLite has no boolean type
  - `bookings` (id, tripId, type, title, reference, date, time, notes): empty text means "not set"
- Dates are stored as `yyyy-MM-dd` text and times as 24-hour `HH:mm` text. Older free-text values are still displayed as they were.
- Upgrades only add tables or nullable columns, so existing data is kept: v1→v2 adds itinerary, v2→v3 adds expenses, v3→v4 adds participants, v4→v5 adds `expenses.paidBy` and `expense_shares`, v5→v6 adds `packing_items`, v6→v7 adds `bookings`, v7→v8 adds `trips.photoPath`, v8→v9 adds `expenses.splitMethod` and `expense_shares.amount`/`percent` (old splits are filled in as equal shares), v9→v10 adds `itinerary.date`/`endTime`/`location` (old "Day N" values are mapped to the trip's dates), v10→v11 adds indexes on `tripId` (and `participantId`) for faster lists and searches. Old expenses get `paidBy = NULL`, meaning "not split". A fresh install runs the same upgrade steps, so new and upgraded databases are identical.
- Backups use their own **format version** (currently 1), separate from the database version, and record the schema version they were made with. A backup from an older schema is upgraded while restoring; one from a newer app version is refused.
- Deleting a trip deletes its itinerary, expenses, expense shares, participants, packing items and bookings in one transaction. Saving or deleting an expense updates its shares in the same transaction.

## How to run

```
flutter pub get
flutter analyze
flutter test
flutter run        # on an Android phone or emulator
```

`sqflite` does not run in Chrome, so test the app on Android. The automated tests use `sqflite_common_ffi` (a dev dependency) to run real SQLite on a computer.

## Running on your Android phone (USB)

### 1. One-time setup on the phone

1. Open **Settings → About phone** and tap **Build number** 7 times, until it says "You are now a developer". On Xiaomi/Redmi phones, tap **MIUI/HyperOS version** instead. On Samsung, look under **Software information**.
2. Go back to **Settings → System → Developer options** (on some phones: **Settings → Additional settings → Developer options**) and turn on:
   - **USB debugging**
   - On Xiaomi/Redmi only: **Install via USB** (needs a SIM card and a Mi account) and **USB debugging (Security settings)**.
3. Connect the phone to the laptop with a USB **data** cable. Some charging-only cables do not work.
4. On the phone, accept the **"Allow USB debugging?"** pop-up. Tick "Always allow from this computer".
5. If the phone asks what the USB connection is for, choose **File transfer**.

### 2. Check that the laptop sees the phone

In the `TripMate` folder, in a terminal (VS Code: Terminal → New Terminal):

```
flutter devices
```

Your phone should be listed, e.g. `Redmi Note 12 (mobile) • 1a2b3c4d • android-arm64`. If it is not:

| Problem | Fix |
|---|---|
| Phone not listed at all | Try another cable or USB port, and set USB mode to File transfer. On Windows, install your phone maker's USB driver (Samsung, Xiaomi and others publish them). |
| Listed as `unauthorized` | Unplug and replug, then accept the pop-up on the phone. If there is no pop-up, use **Developer options → Revoke USB debugging authorisations** and reconnect. |
| More than one device (e.g. an emulator is open) | Use `flutter run -d <device id>` with the id shown by `flutter devices`. |

### 3. Run the app

```
flutter pub get
flutter run
```

- The first build takes a few minutes; later runs are much faster.
- The app opens on the phone by itself and stays installed afterwards, as **TripMate**.
- While `flutter run` is running, use these keys in the terminal:
  - `r`: hot reload, to see code changes instantly.
  - `R`: full restart.
  - `q`: quit (the app stays on the phone).
- `flutter run` makes a **debug** build, which can feel slower. To try real speed and smoothness (for the animations and the demo):

  ```
  flutter run --release
  ```

### 4. Install without the laptop (APK file)

```
flutter build apk --release
```

This makes `build\app\outputs\flutter-apk\app-release.apk`. Install it either way:
- **Over USB:** with the phone connected, run `flutter install`.
- **Without a cable:** copy the APK to the phone (WhatsApp to yourself, Google Drive, or USB) and open it. Allow "Install unknown apps" when Android asks.

### 5. Wireless (no cable, Android 11 or newer, same Wi-Fi)

1. **Developer options → Wireless debugging** → turn on → **Pair device with pairing code**.
2. On the laptop, using the IP, port and code shown on the phone:
   ```
   adb pair 192.168.1.5:37000      (then type the 6-digit code)
   adb connect 192.168.1.5:41000   (the port shown on the Wireless debugging screen)
   flutter run
   ```
   `adb` is in the Android SDK folder: `%LOCALAPPDATA%\Android\Sdk\platform-tools`.

### Important for testing

- **Your data stays on the phone** between runs, and `flutter run` again keeps it too. **Uninstalling** the app deletes all trips, photos and expenses.
- To test that **upgrading keeps old data**:
  1. Install an older version (e.g. check out an older commit and run `flutter run`).
  2. Add some trips.
  3. Switch back to the latest code and run `flutter run` again, *without uninstalling*.

  The old trips must still be there.
- **"Choose photo"** opens the phone's own photo picker. It needs no permission on Android.
- Then go through the device checklist in **Testing status** below.

## Testing status

- `flutter analyze`: no issues. `flutter test`: 188 tests pass (2 more, which render screenshots, run only on request). They cover unequal splits (paisa-exact amounts and percentages, the form and its messages), calendar dates for activities (legacy mapping, trip date changes, the date strip), search and filters (SQL escaping of `%` and `_`, every filter, the screens), the PDF report (content, page numbers, many-page trips, photo fallback, file name), backup and restore (round trip with photos, rejection of damaged or tampered files, rollback on failure, restoring older-schema backups, the Settings screen), plus the validation rules, formatting, form dialogs, the database upgrades (from every older version, v1 to v7, up to the latest, with fresh and upgraded schemas compared), a check that deleting a trip leaves no orphan rows in any table, participant and split-expense storage, the packing checklist, bookings, the fuel estimate, the trip summary, trip status and home order, trip photos (storage, fallback, form), the landscape painting and animations, layouts for sideways phones, balance and settle-up maths (including 200 randomly generated trips), trip deletion clean-up, and screen layout at 360dp phone width.
- `flutter build apk --debug` succeeds.
- Not tested yet on a real Android device (please check by hand before the demo):
  1. Create, edit and delete a trip; close the app fully and reopen it, and the data is still there.
  2. Itinerary, expenses, people, split expenses and balances.
  3. Packing: add common items, tick some, "Untick all".
  4. Bookings: add one with a date and time, then copy the reference.
  5. Fuel estimator: "Save as expense", then check it appears in Expenses.
  6. Trip overview: counts update after coming back from each section.
  7. Install this version over an older installed version, and the old trips are still there.
  8. Unequal split by Amount and by %, then check the balances.
  9. Itinerary: date strip, an activity with start and end time; then edit the trip's dates so an activity falls outside, and confirm "Save and unschedule".
  10. Search and filters on expenses, bookings and itinerary.
  11. Trip report: preview, Share (e.g. to WhatsApp) and Save (choose a folder), then open the saved PDF.
  12. Backup: Create → Save to phone; delete a trip; Restore the saved ZIP; the trip and its photo come back. Also try restoring a file that is not a backup.

## Demo walkthrough (for the presentation)

1. Create a trip, e.g. "Northern Areas", Hunza, 10–14 Dec, budget PKR 80,000.
2. Edit the trip and choose a cover photo (or keep the painted landscape). Tap the trip: the picture grows into the overview, which shows 5 days, budget per day, and an empty section list.
3. Itinerary: add "Day 1, 9:00 AM, Drive from Islamabad".
4. People: add Ali, Sara and Usman. Expenses: add "Hotel PKR 30,000, paid by Ali, shared by all 3", and "Dinner PKR 6,000, paid by Sara".
5. Group split shows who owes whom, e.g. "Usman pays Ali …".
6. Fuel estimator: 600 km one way, round trip, 12 km/l, PKR 265/litre gives PKR 26,500; then "Save as expense".
7. Packing: "Add common items" and tick a few to show the progress bar.
8. Bookings: add the hotel with a reference number.
9. Back on the overview: spending by category, over/under budget, and all the counts.
10. Expenses: add a "Jeep PKR 9,000" split by **Amount** (5,000 / 2,000 / 2,000), then search "jeep" and filter by category.
11. Overview → **Generate Trip Report**, preview the PDF, then **Share**.
12. Settings → **Create backup** → Share/Save; then **Restore backup** to show the check and the warning.
13. Explain the database: 7 tables in SQLite, versioned upgrades v1→v11, and transactions for deletes, split expenses and restore.

## Known limitations

- Sharing, saving and picking files use the phone's own screens; the automated tests replace those with fakes, so they must be checked on a device.
- The PDF uses the Roboto font, so Urdu text in names or notes will not display correctly in the report.
- A restore replaces all data. Its safety comes from one SQLite transaction (if it fails, everything rolls back) rather than a separate copy of the database file.
- There are no SQLite foreign keys; instead, the app deletes a trip's child rows itself in one transaction, and a person used in an expense cannot be removed.
- Booking and expense dates are not checked against the trip's dates, so a booking can be saved for any day.
- Trip photos are copies kept in the app's folder; they take some storage (photos are scaled down to 1600 px when picked).
- Data lives only on the phone (by design: no server). Make a backup ZIP and keep it elsewhere before uninstalling.
