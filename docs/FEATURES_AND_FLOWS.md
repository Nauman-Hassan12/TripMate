# TripMate: Features, User Flows and How It Works

TripMate is an **offline mobile app for planning trips and managing trip money**. It is built with Flutter (Dart) and stores everything on the phone in an SQLite database. There is no account, no server and no internet connection, so it works in places with no signal, such as the northern areas.

It covers the whole life of a trip:

| When | What the app helps with |
|---|---|
| Before the trip | Plan the dates, budget, itinerary, bookings, packing list and fuel cost |
| During the trip | Record expenses, see the budget left, check bookings, tick off what is packed |
| After the trip | Work out who owes whom in the group and see where the money went |

---

## Contents

1. [Feature list](#1-feature-list)
2. [Screen-by-screen flows (tap X → Y happens)](#2-screen-by-screen-flows)
3. [Complete user journeys](#3-complete-user-journeys)
4. [How it works inside](#4-how-it-works-inside)
5. [Validation rules](#5-validation-rules)
6. [Error, empty and loading handling](#6-error-empty-and-loading-handling)
7. [Testing](#7-testing)
8. [Limitations and possible future work](#8-limitations-and-possible-future-work)

---

## 1. Feature list

TripMate has **15 modules**. Every module reads and writes to the same SQLite database.

| # | Module | What the user can do |
|---|---|---|
| 1 | **Trips** | Create, view, edit and delete trips with name, destination, start/end dates, budget (PKR) and an optional cover photo |
| 2 | **Trip overview** | See one trip's dashboard: length, budget per day, spending per day, spending by category, and live counts for every section |
| 3 | **Itinerary (calendar)** | Plan activities on real trip dates with start/end time and location; a date strip shows each day |
| 4 | **Expenses** | Record spending with category, date and notes; see budget used, remaining or over budget |
| 5 | **People** | Add the friends sharing the trip's costs |
| 6 | **Split expenses** | Mark who paid and who shares an expense: equally, by custom amounts, or by percentage |
| 7 | **Balances / settle up** | See what each person paid, their fair share, who owes money, and the fewest payments needed to settle everyone |
| 8 | **Packing checklist** | Keep a categorised packing list, tick items off, see "X of Y packed" |
| 9 | **Bookings** | Save hotel, bus, flight, train and car bookings with reference numbers, dates and notes |
| 10 | **Fuel estimator** | Calculate the fuel cost of a road trip, split it per person, and save it as an expense |
| 11 | **Cover pictures** | Each trip gets a painted landscape, or the user can choose their own photo from the gallery |
| 12 | **Trip status and smart ordering** | Each trip shows "In 12 days", "Day 2 of 4" or "Finished"; current trips appear first |
| 13 | **Search and filters** | Search and filter expenses, bookings and activities |
| 14 | **PDF trip report** | A professional A4 report of the whole trip to preview, share or save |
| 15 | **Backup and restore** | Save all data and photos to one ZIP file, and restore it safely |

Cross-cutting features:
- **Works fully offline.** Data is saved on the phone and survives closing the app.
- **Safe upgrades.** The database has gone through 11 versions, and older data is kept on every upgrade.
- **No half-saved data.** Related changes are saved together using transactions.
- **Input validation** on every form, with clear messages.
- **Confirmation before deleting** anything.
- **Animations:** smooth screen changes, list items appearing one by one, gliding progress bars.
- **Phone held sideways and tablets** use a two-column layout.

---

## 2. Screen-by-screen flows

### 2.1 Opening the app → Home screen

When the app opens, it opens the database (creating or upgrading it if needed) and loads all trips.

**What the Home screen shows:**
- A **header picture** (green mountain landscape, with the sun rising once) showing:
  - **Trips: N**
  - **Combined budget: PKR X** (all trips' budgets added up)
  - **Now: <trip> · Day 2 of 4** or **Next: <trip> · In 12 days**
- A hint: *"Tap a trip to see its overview, budget and bookings."*
- One **card per trip**, ordered:
  1. trips happening now
  2. upcoming trips, soonest first
  3. finished trips, most recent first
  4. trips without proper dates

**Each trip card shows:**
- A picture banner with the trip name, and a **status label**:

  | Label | When |
  |---|---|
  | In N days / Starts tomorrow | trip has not started (teal) |
  | Starts today / Day N of M | trip is happening now (green) |
  | Finished | end date has passed (grey) |

- Destination, dates with length (*"22 Dec 2026 – 26 Dec 2026 · 5 days"*), and budget.
- Three shortcut buttons: **Itinerary**, **Expenses**, **Packing**.
- A **⋮ menu**: Bookings, Fuel estimator, Trip report, Edit trip, Delete trip.
- A **Settings** (gear) button in the top bar opens Data management (see 2.12).

**What each action does on Home:**

| User does | What happens |
|---|---|
| Taps **+ New trip** | Trip form opens (see 2.2) |
| Taps **the card** | Trip overview opens; the picture smoothly grows into the overview header |
| Taps **Itinerary / Expenses / Packing** | Opens that screen for this trip |
| ⋮ → **Bookings** | Opens the bookings screen |
| ⋮ → **Fuel estimator** | Opens the fuel calculator |
| ⋮ → **Edit trip** | Opens the trip form filled with this trip's data. If the new dates leave some activities outside the trip, a dialog lists them ("N activities are outside the new dates"); **Save and unschedule** saves the trip and moves them to "Not scheduled" in one transaction, **Cancel** changes nothing. |
| ⋮ → **Delete trip** | Asks *"Delete "<name>"? This also deletes its itinerary, expenses, people, packing list and bookings. This cannot be undone."* **Delete** removes the trip **and all its data in one transaction**, deletes its photo file, and shows "Trip deleted". **Cancel** does nothing. |
| No trips yet | Shows "No trips yet", a short description, and a **Create your first trip** button |
| Database cannot be read | Shows the error and a **Retry** button |

### 2.2 Trip form (New trip / Edit trip)

| Field | Behaviour |
|---|---|
| Trip name | Required |
| Destination | Required; also decides which landscape colours the trip gets |
| Start date | Tapping opens a calendar date picker |
| End date | Date picker; cannot be before the start date |
| Budget | Number in PKR; commas allowed ("25,000"); 0 allowed; negative not allowed |
| Cover picture | A preview of the trip's picture |

| User does | What happens |
|---|---|
| **Choose photo** | The phone's photo picker opens. The chosen photo (scaled to 1600 px) appears in the preview, and the button becomes **Change photo**. |
| **Use landscape** | Removes the photo; the painted landscape returns |
| **Save** with errors | Each invalid field shows its message in red; nothing is saved |
| **Save** when valid | **New trip:** the photo is **copied into the app's private folder**, then the trip is saved and a card appears with "Trip created". **Edit:** the trip is updated and "Trip updated" is shown; if the photo was replaced or removed, the old photo file is deleted. |
| **Cancel** | Closes the form; nothing changes |

### 2.3 Trip overview (tap a trip card)

A dashboard for one trip with a large picture header that shrinks into the top bar while scrolling.

| Card | Shows |
|---|---|
| **Details** | Destination; dates and length ("· 5 days"); status ("In 12 days") |
| **Budget** | Budget; spent; **Remaining** (or **Over budget by**, in red); budget per day; average spent per day |
| **Spending by category** | Each category's total and percentage, largest first, with a bar each (e.g. Accommodation PKR 30,000 · 48%) |
| **Sections** | A row for each part of the trip with a live count |

| Tapping the row | Opens | Count shown |
|---|---|---|
| Itinerary | Itinerary screen | "4 activities" |
| Expenses | Expenses screen | "3 expenses · PKR 62,500" |
| People | People screen | "2 people" / "Nobody added yet" |
| Packing | Packing list | "1 of 2 packed" / "No items yet" |
| Bookings | Bookings screen | "1 booking · first: Eagle Nest, 21 Dec 2026" |
| Fuel estimator | Fuel calculator | "Work out the fuel cost of driving there" |
| Balances | Balances screen | "No split expenses yet" / "Everyone is settled up" / "2 payments to settle up" |

Below the sections, a **Generate Trip Report** card (and a PDF button in the top bar) opens the report screen (see 2.11).

When the user comes back from any of these screens, **the overview reloads its numbers**. For example, after adding an expense, "Spent" and the category bars update straight away.

### 2.4 Itinerary

**Shows:** a **date strip** with a chip for every trip day (plus all days and, when needed, "Not scheduled"), and activities under headings such as **"Wednesday, 23 December – Day 2"**. Within a day, activities without a time come first, then in time order. Each activity shows its title, time range ("9:30 AM – 11:00 AM"), location and notes. A day with nothing planned says "Nothing planned for this day yet."

| User does | What happens |
|---|---|
| Tap a day chip | Shows only that day; **+ Activity** then starts on that date |
| **+ Activity** | Form: Date (calendar limited to the trip's dates), Start time and End time (optional, clearable; the end must be after the start), Activity (required), Location, Notes |
| Save | "Activity added"; the activity appears under its date in the correct order |
| **Search** (magnifier) | Search box for title, location and notes, with **Dates** and time filters ("Any time" / "With a time" / "Without a time"). Tapping a result closes search and highlights that activity. |
| Activities from an older version | "Day 3" is moved to the trip's third date. If that is outside the trip, it goes under **Not scheduled** and shows *Was "Day 10"* until given a date. |
| Tap an activity / ⋮ → Edit | Same form, filled in; "Activity updated" |
| ⋮ → Delete | Asks *Delete "<title>"?*, then "Activity deleted" |

### 2.5 Expenses

**Shows:**
- **Budget summary:** trip budget, total spent, remaining (green) or over budget by (red). A progress bar shows how much of the budget is used (red when over), and a warning "You are over your trip budget." appears when over.
  - A **zero budget** is handled safely: the app never divides by zero.
- **Group split card** (when the trip has people): "3 people · 2 split expenses", with **Who owes whom ›**.
- Expense cards with title, **amount**, category and date, and for split expenses *"Paid by Ali · shared by 3"* or *"Paid by Ali · for Sara"*.

| User does | What happens |
|---|---|
| **+ Add expense** | Form: Title, Amount (PKR), Category (Food, Transport, Accommodation, Shopping, Activities, Other), Date (calendar), Notes |
| Choose **Paid by** = a person | A **"Shared by"** section appears with a chip per person, all ticked by default, and a **Equal / Amount / %** switch |
| **Equal** | Shows each person's share live ("PKR 1,000 each") |
| **Amount** | A PKR box per person; the status line says "PKR 500 remaining to allocate.", "Allocated amounts exceed the expense by PKR 200." or "Fully allocated." Saving is blocked until it adds up exactly. |
| **%** | A percentage box per person; "Total allocated: 80%". Saving is blocked until it is exactly 100%. Shares are turned into paisa so they add up exactly. |
| Untick everyone | Error: "Choose at least one person who shares this" |
| Paid by = **Not split** | The expense counts towards the budget but not towards group balances |
| Save | "Expense added"; the summary and bar update. The expense and its "shared by" list are saved **together in one transaction**. |
| Tap an expense / ⋮ → Edit | Form filled in, including payer and sharers |
| ⋮ → Delete | Asks *Delete "<title>"? PKR X will be removed from this trip.*; deletes the expense and its shares together |
| **People** (top-right) | Opens the People screen; on return, the expense list reloads |
| **Who owes whom ›** | Opens Balances |
| Type in the **search box** (pinned at the top) | Matches title and notes as you type (after a short pause); "2 of 5 expenses · PKR 30,100" or **"No matching expenses found."** |
| **Filters** | A sheet with category, date (All dates / Today / This week / This month / Custom range), minimum and maximum amount, paid by, and split method; **Show results** applies them. Active filters appear as chips that can be removed one by one, or all at once. The budget summary always uses all expenses. |

### 2.6 People

| User does | What happens |
|---|---|
| **Add person** | Name dialog; rejects an empty name and a name already on this trip (case-insensitive: "ali" = "Ali") |
| ⋮ → Rename | Same dialog; renaming updates every expense automatically, because expenses store the person's id, not their name |
| ⋮ → Remove (person not used) | Asks *Remove <name>?*, then removes them |
| ⋮ → Remove (person used in an expense) | **Blocked**: *"Ali cannot be removed yet. Ali paid for or shares 2 expenses. Edit those expenses to remove Ali first, so the totals stay correct."* |

### 2.7 Balances (who owes whom)

- **Group spending: PKR X**, the total of split expenses. It notes how many expenses are not split and therefore not included.
- **Settle up:** the list of payments that makes everyone even, e.g. **Usman pays Ali PKR 12,000**. It shows "Everyone is settled up" if nobody owes anything.
- **Each person:** "Paid PKR X · Share PKR Y" and either **Gets back PKR X** (green), **Owes PKR X** (red) or **Settled**.

### 2.8 Packing checklist

**Shows:** a progress card (**"3 of 10 packed"**, or **"All packed!"** with a green bar), and items grouped under Clothes, Toiletries, Documents, Electronics, Medicine and Other.

| User does | What happens |
|---|---|
| Tick an item | Saved immediately; the item is crossed out and greyed; the progress bar moves |
| **Add item** | Name and category; duplicate names are rejected ("This item is already on the list") |
| ⋮ → **Add common items** | Adds a starter list of 10 items (CNIC, cash and cards, charger, power bank, warm jacket, extra clothes, toothbrush, sunscreen, first aid kit, water bottle), **skipping any already on the list**, all in one transaction. Shows "Added 10 items", or "All common items are already on the list". |
| ⋮ → **Untick all** | Asks for confirmation, then unticks everything (useful for packing for the trip home). Disabled when nothing is ticked. |
| Item ⋮ → Edit / Remove | Edit the name or category, or remove it after confirmation |

### 2.9 Bookings

**Shows:** booking cards in **date order** (dated ones first, earliest first; undated ones last). Each has an icon for its type (hotel, bus, flight, train, car, other), the title, "Flight · 10 Dec 2026 · 6:40 AM", **Ref: XK9P2**, and notes.

| User does | What happens |
|---|---|
| **+ Add booking** | Form: Type, Title (required), Reference/seat, Date (optional, opens on the trip's start date), Time (optional), Notes (address, phone). Date and time can be cleared. |
| Tap the **copy** icon next to Ref | The reference number is copied to the clipboard; "Reference copied" |
| ⋮ → Edit / Delete | Edit the booking, or delete it after confirmation |
| Search box / type chips / **Dates** | Search title, reference and notes; filter by booking type and date range; **Clear filters** resets them |

### 2.10 Fuel estimator

**Inputs:** distance one way (km), **Round trip** switch (on by default), car mileage (km per litre, default 12), fuel price (PKR per litre), and people sharing. The number of people starts at the trip's number of people.

**The result updates while typing:**
- **Total distance** = distance × 2 if round trip
- **Fuel needed** = distance ÷ mileage
- **Estimated cost** = litres × price
- **Each person** = cost ÷ people

*Example:* 300 km one way, round trip, 12 km/l, PKR 265/litre → 600 km → 50 litres → **PKR 13,250**, or PKR 4,417 each for 3 people.

| User does | What happens |
|---|---|
| Enters an invalid value (0, negative, letters) | The field shows an error and no result is shown |
| **Save as expense** | Adds a **Transport** expense "Fuel (estimate)", rounded to whole rupees and dated on the trip's start date, with the details in its notes ("600 km at 12 km/l, PKR 265/litre"). It then appears in Expenses, the budget and the overview. |

### 2.11 Trip report (PDF)

Opened from the overview (**Generate Trip Report**) or the trip's ⋮ menu. The PDF is built in the background ("Creating your PDF…"), so the app does not freeze.

| Section | Contents |
|---|---|
| A. Cover | Trip name, destination, dates, photo or landscape colour, created date |
| B. Trip overview | Destination, dates, length, status, people, counts |
| C. Budget summary | Budget, spent, remaining / over budget, per day, spending by category |
| D. Expenses | Table: date, title, category, paid by, split, amount (headers repeat on every page) |
| E. Group financial summary | Each person's paid / share / net, and the settle-up payments |
| F. Itinerary | Activities by date, with time range and location; unscheduled ones listed separately |
| G. Bookings | Type, title, reference, date and time |
| H. Final summary | The key totals in one place |

Every page has "Page N of M". Buttons: **Preview** (zoomable), **Share** (any app, e.g. WhatsApp), **Save** (choose a folder), **Generate again**.

### 2.12 Settings → Data management (backup and restore)

| User does | What happens |
|---|---|
| **Create backup** | Builds `TripMate_Backup_yyyy-MM-dd.zip` (all tables as JSON + trip photos). "Backup ready" shows the size and counts; **Share** or **Save to phone**. "Backup shared"/"Backup saved", and the **Last backup** card updates. |
| **Restore backup** | Pick a ZIP. It is fully checked first; a bad file shows **"Cannot restore this backup"** with the reason (e.g. "This file is not a valid ZIP backup."). A good file shows what it contains and the warning *"Restoring this backup may replace your existing TripMate data. Make sure you have a recent backup before continuing."* **Restore** (red) replaces everything in one transaction; "Backup restored". **Cancel** changes nothing. |
| **Backup information** | Explains what a backup contains and how to keep it safe |

---

## 3. Complete user journeys

**A. Planning a group trip from scratch**
1. Home → **+ New trip** → "Northern Areas", Hunza, 22–26 Dec, budget PKR 80,000 → choose a photo → **Save**.
2. The card appears: **"In 12 days · 5 days"**; the header says *"Next: Northern Areas · In 12 days"*.
3. Tap the card → overview: 5 days, budget per day PKR 16,000, all sections empty.
4. **Itinerary** → add "Day 1, 9:00 AM, Drive from Islamabad", "Day 2, Attabad Lake" and so on.
5. **Bookings** → add "Hotel: Eagle Nest, Ref R-778, 22 Dec".
6. **Packing** → **Add common items** → 10 items appear in categories.
7. **Fuel estimator** → 600 km, round trip, 12 km/l, PKR 265 → **Save as expense** (PKR 26,500, Transport).
8. Back on the overview, every count is updated.

**B. During the trip: tracking and splitting money**
1. Expenses → **People** → add Ali, Sara, Usman.
2. **Add expense**: "Hotel PKR 30,000, Accommodation, paid by Ali, shared by all 3" → each share is PKR 10,000.
3. **Add expense**: "Dinner PKR 6,000, paid by Sara, shared by all".
4. The summary shows spent and remaining; the bar moves; it turns red if over budget.
5. **Who owes whom** → "Usman pays Ali PKR 12,000", "Sara pays Ali PKR 6,000". Each person's paid, share and status are listed.

**C. On the way back**
1. Packing → **Untick all** → tick items again while packing for home.
2. The card now shows **"Day 5 of 5"**, and later **"Finished"**; finished trips move below the current and upcoming ones.

---

## 4. How it works inside

### 4.1 Architecture (layers)

```
Screens (lib/screens)      what the user sees; forms validate input and return objects
   │  calls
Database layer             TripDatabase: every SQL query, transactions, schema upgrades
(lib/database)
   │  reads/writes
SQLite file (tripmate.db)  on the phone

Models (lib/models)        Trip, ItineraryItem, Expense, Participant, PackingItem, Booking:
                           convert between Dart objects and database rows (toMap/fromMap)
Utils (lib/utils)          pure logic, no UI: money/date formatting, validation,
                           settlement maths, fuel maths, trip summary, photo storage
Widgets (lib/widgets)      reusable UI: landscape painting, trip picture, animations,
                           confirm dialogs
```

Design rules:
- **Forms never touch the database.** A form only validates and returns an object; the screen saves it.
- **All SQL is in one class**, which makes it easy to check and explain.
- **Calculations live in plain functions** (in `utils`), so they can be unit tested without the UI.

### 4.2 Database (SQLite, version 11, 7 tables)

| Table | Columns | Purpose |
|---|---|---|
| `trips` | id, name, destination, startDate, endDate, budget, photoPath | One row per trip; photoPath is NULL when using the landscape |
| `itinerary` | id, tripId, day, time, title, notes, date, endTime, location | Activities; `date` empty = not scheduled |
| `expenses` | id, tripId, title, amount, category, date, notes, paidBy, splitMethod | Spending; paidBy = person id, or NULL if not split; splitMethod = equal / amount / percent |
| `participants` | id, tripId, name | People on a trip |
| `expense_shares` | expenseId, participantId (primary key: both), amount (paisa), percent | Who shares each split expense and how much (a many-to-many link table) |
| `packing_items` | id, tripId, name, category, packed (0/1) | Packing list |
| `bookings` | id, tripId, type, title, reference, date, time, notes | Bookings |

Dates are stored as `yyyy-MM-dd` and times as `HH:mm`, so they sort correctly as text.

**Upgrades (migrations).** The app was built in steps, and each step that changed the database raised its version. When the app starts, SQLite reports the version on the phone, and the app runs only the missing steps:

| Version | Change |
|---|---|
| v1 | `trips` |
| v2 | + `itinerary` |
| v3 | + `expenses` |
| v4 | + `participants` |
| v5 | + `expenses.paidBy`, + `expense_shares` |
| v6 | + `packing_items` |
| v7 | + `bookings` |
| v8 | + `trips.photoPath` |
| v9 | + `expenses.splitMethod` (default `equal`), + `expense_shares.amount` and `percent`; existing splits filled in as exact equal shares |
| v10 | + `itinerary.date`, `endTime`, `location`; existing "Day N" mapped to the trip's Nth date |
| v11 | Indexes on `tripId` in each child table and on `expense_shares.participantId` |

Every step only **adds** a table, a column with a default, or an index (v9 and v10 also fill the new columns from the old data inside the same upgrade), so existing data is never lost. A fresh install runs the same steps, so a new phone and an upgraded phone end up with identical databases. Tests check this from every older version. This was also confirmed on the Android emulator: a trip saved by an older version was still there after upgrading.

**Keeping data consistent (transactions):**
- **Deleting a trip** deletes its expense shares, expenses, itinerary, people, packing items, bookings and the trip itself **in one transaction**. If anything fails, nothing is deleted, so no "orphan" rows are left.
- **Saving an expense** saves the expense row and its `expense_shares` rows together.
- **Add common items** inserts all items together.
- **Changing trip dates** and unscheduling activities happen together.
- **Restoring a backup** deletes and re-inserts all 7 tables in one transaction. New photo files are written first and removed again if the database step fails; the old photos are removed only after success.
- **A person cannot be deleted** while any expense uses them (as payer or sharer).

### 4.3 Group split and settle-up algorithm (`utils/settlement.dart`)

1. **Work in paisa (whole numbers)**, not rupees with decimals, to avoid rounding errors. PKR 1,000 split 3 ways = 100,000 paisa → 33,334 + 33,333 + 33,333. The leftover paisa go to the first people, so the **shares always add up exactly**.
2. For every split expense: the **payer is credited** the full amount, and each **sharer is charged** their share:
   - **Equal:** as above.
   - **Amount:** the stored paisa amounts (they must add up to the expense).
   - **Percent:** percentages become paisa by the *largest remainder* method: each person gets the rounded-down part, then the leftover paisa go to those with the largest remainders (ties by order). So the shares always add up exactly.
3. Each person's **net = paid − share**. Positive means others owe them; negative means they owe.
4. **Settle up (greedy):** repeatedly, the person who **owes the most** pays the person who is **owed the most**, as much as possible. This needs **at most (number of people − 1) payments**. Ties are broken by id, so the list is always the same.
5. Tested on **200 randomly generated trips**: the balances always sum to zero, and the payments always settle everyone exactly.

### 4.4 Other calculations

| Feature | Rule |
|---|---|
| Trip length | end date − start date + 1 (10–12 Dec = 3 days); calculated in UTC so a daylight-saving change cannot lose a day |
| Trip status | before start → "In N days" (or "Starts tomorrow"); during → "Day N of M" (or "Starts today"); after end → "Finished" |
| Home order | now → upcoming (soonest first) → finished (most recent first) → no dates (newest first) |
| Budget per day / spent per day | budget ÷ days, spent ÷ days |
| Category breakdown | total per category ÷ total spent, sorted largest first |
| Budget bar | spent ÷ budget, capped at 100%; a zero budget shows full only if something was spent |
| Fuel | km (× 2 for a round trip) ÷ km/l × price; per person = cost ÷ people |

### 4.5 Pictures and photos

- **Painted landscapes** (`widgets/landscape_scene.dart`) are drawn with Flutter's `CustomPainter`: sky gradient, sun with glow, clouds, three mountain layers (the far one with snow caps), a lake with ripples, and pine trees.
  - A trip's destination and id are turned into a **fixed number (seed)**, which chooses one of 4 colour styles and the mountain shapes. So the **same trip always gets the same picture**, and it needs no image files or internet.
- **Photos** (`utils/photo_store.dart`): the chosen photo is **copied** into the app's private folder.
  - Replacing a photo or deleting the trip deletes the old copy.
  - If a photo file goes missing, the app shows the landscape instead of crashing.

### 4.5a Search, report and backup inside

- **Search** builds one SQL query with `?` parameters (never string-joining user input). User text is escaped so `%` and `_` are matched literally (`LIKE ? ESCAPE '\'`). The v11 indexes keep it fast.
- **PDF** (`utils/trip_report.dart`) uses the `pdf` package with bundled Roboto fonts (so it works offline) and runs in a background isolate (`Isolate.run`).
- **Backup** (`utils/backup_service.dart`) writes `backup.json` (app id, backup format version 1, schema version, created time, all tables) and `photos/…` into a ZIP using `archive`. Before restoring, it checks the app id, versions, every table and column, value types and allowed values, duplicate ids, links between rows (e.g. an expense's trip exists), and that every photo is a real image with a safe name.

### 4.6 Animations

| Animation | Where |
|---|---|
| The picture grows from the card into the overview header (Hero) | Card → overview |
| Fade-forward page transitions | Every screen change |
| List items fade in and slide up one after another | All lists |
| Cross-fade between loading, empty and content | All screens |
| Progress bars glide to new values | Budget, packing, categories |
| Strike-through fades in when ticking | Packing |
| The sun rises once | Home header |

All animations run once and stop, so they don't drain the battery.

---

## 5. Validation rules

| Form | Rule | Message |
|---|---|---|
| Trip | Name required | "Enter a trip name" |
| Trip | Destination required | "Enter a destination" |
| Trip | Start date required | "Pick a start date" |
| Trip | End date required, not before start | "Pick an end date" / "End date cannot be before start date" |
| Trip | Budget: a number ≥ 0 (commas allowed) | "Enter a budget" / "Enter a valid number" / "Budget cannot be negative" |
| Activity | Day and activity required | "Enter a day" / "Enter an activity" |
| Expense | Title required | "Enter a title" |
| Expense | Amount a number > 0 | "Enter an amount" / "Enter a valid number" / "Amount must be greater than 0" |
| Expense | Split needs at least one sharer | "Choose at least one person who shares this" |
| Person | Name required, unique on the trip | "Enter a name" / "This name is already added" |
| Packing item | Name required, unique on the list | "Enter an item" / "This item is already on the list" |
| Booking | Title required | "Enter a title" |
| Fuel | Distance, mileage and price > 0; people a whole number ≥ 1 | "Must be greater than 0" / "Enter a valid number" / "At least 1 person" |

---

## 6. Error, empty and loading handling

- **Loading:** a spinner while data is read; it cross-fades into the content.
- **Empty:** every screen says what to do next ("No bookings yet. Save hotel, bus, flight…").
- **Errors:** if the database cannot be read, the screen shows the reason and a **Retry** button. If saving fails, a message appears ("Could not save expense: …") and nothing is half-saved.
- **Deleting** always asks for confirmation, with a red button.
- **Old data:** dates or categories from older versions are still shown, rather than causing a crash.

---

## 7. Testing

**TESTCOUNT automated tests** run on a computer using a real SQLite database (`flutter test`), plus `flutter analyze` with no issues. They cover:
- Every validation rule and formatting function (money, dates, times).
- Every form dialog: valid input, invalid input, editing.
- **Database upgrades from every older version (v1–v10) to v11**, checking that data is kept and that fresh and upgraded databases match (built from frozen copies of each old schema).
- Unequal splits: amounts, percentages (exact to the paisa), the form's messages, and balances.
- Calendar itinerary: legacy "Day N" mapping, the date strip, end-time checks, unscheduling on trip date changes.
- Search and filters: each filter, combinations, `%`/`_` escaping, and the screens.
- The PDF report: contents of every section, page numbers, long trips, a missing photo.
- Backup and restore: a full round trip with photos, damaged/tampered/newer-version files refused, rollback on failure, older-schema backups, and the Settings screen flow.
- That deleting a trip leaves **no orphan rows** in any table and does not touch other trips.
- The settle-up maths, including **200 random trips**.
- The fuel, trip length, status, ordering and summary calculations, including year-end and daylight-saving edge cases.
- Photo storage: copying, cleaning up, and falling back to the landscape.
- Screens checked at phone width (360 dp) and with the phone sideways (800 × 360) for layout overflow.
- The animations finishing.

**On the Android emulator (Pixel 7, Android 16):** the app installed and opened, and data saved by an older version survived the upgrade.

---

## 8. Limitations and possible future work

**Current limitations:**
- Booking and expense dates are not checked against the trip's dates.
- There is no sync between phones; moving data means a backup ZIP (by design: no server).
- Share, save and file-picker screens belong to the phone and were tested with fakes in the automated tests; they need checking on a device.
- The PDF font (Roboto) has no Urdu letters.
- A restore replaces all data (it does not merge).

**Possible future work:**
- Marking a payment as "settled".
- Automatic scheduled backups.
- Charts for spending over time.
- Reminders before a booking date.
- A dark theme.
