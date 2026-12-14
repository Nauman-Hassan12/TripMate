Create a small, polished PDF (about 8–10 pages) that documents the user interface of **TripMate**, my Flutter mobile app. It is for my semester project report and viva. The PDF should show how every screen looks (drawn phone mockups at 360 × 780 dp portrait, plus one sideways example) and list every UI detail below: colours, text, layout, states and animations. Be faithful to this description: don't invent screens, features or wording. Use clean, modern styling that matches the app's own colours.

Suggested structure:
1. Cover
2. Design system
3. Home
4. Trip overview
5. Itinerary and Expenses
6. People and Balances
7. Packing and Bookings
8. Fuel estimator and the forms
9. Animations, sideways layout, and empty/loading/error states
10. Summary of user flows

---

## 1. About the app

TripMate is an offline trip planner and expense tracker for Pakistan. Currency is PKR. All data is stored on the phone in SQLite, with no account and no internet. A user creates trips, then plans the itinerary, records expenses and splits them between friends, keeps a packing checklist, saves bookings, estimates fuel cost, and sees a summary of each trip.

## 2. Design system

- **Framework:** Flutter, Material 3 (Material You).
- **Colours:**
  - Seed colour: **#176B5B** (deep teal-green). The whole colour scheme is generated from this seed.
  - Primary: teal-green.
  - Buttons: light mint (#CDE8DF-ish tonal buttons with dark green text).
  - Surface: very light green-grey (#F4FBF7-ish), cards slightly darker (#EEF3F0-ish).
  - Error: red. Success: green (#2E7D32).
- **Font:** Roboto, the Material default.
  - Trip names on pictures: bold white, 20 sp, soft black shadow.
  - Section titles: Material "titleMedium".
- **Cards:** Material 3 cards with rounded corners (~12 dp) and a soft shadow.
  - The home header picture has 20 dp corners.
  - Lists use 12–16 dp outer padding, plus 88 dp bottom padding so the floating button never covers the last card.
- **Floating action button:** extended FAB, bottom-right, light mint, with an icon and label ("New trip", "Add expense", "Add item", "Add booking", "Activity", "Add person").
- **Menus:** "⋮" popup menus for Edit / Delete on every card.
- **Dialogs:** rounded Material 3 alert dialogs with a "Cancel" text button and a filled "Save" button. Destructive confirmations use a **red** filled button ("Delete", "Remove", "Untick all").
- **Snackbars:** short messages at the bottom ("Trip created", "Booking added", "Reference copied", "Added PKR 6,625 to expenses").
- **Money format:** "PKR 25,000", with a thousands separator and no decimals for whole amounts ("PKR 850.50" otherwise).
- **Dates:** shown as "10 Dec 2026". Times are shown as "2:30 PM".

### Landscape pictures (key visual element)

There are no photo files. Every trip gets a **landscape painted in code**:
- Sky gradient.
- A glowing sun with 2–3 soft white clouds.
- **Three layers of mountains**: far, middle and near. The far layer has white snow caps.
- A calm **lake** at the bottom with a few short white ripple lines.
- **Pine-tree silhouettes** along the shore.
- A dark fade at the bottom of the picture (transparent → 60% black), so white text on top stays readable.

There are four colour styles. A trip always gets the same one, chosen from its destination:

| Style | Sky (top → bottom) | Sun | Far / middle / near mountains | Lake | Trees |
|---|---|---|---|---|---|
| Morning | #FF9E7A → #FFE3B8 | #FFF3B0 | #B29BC2 / #7D6FA6 / #44497D | #8FB0D0 | #2B3558 |
| Day | #3D8FD6 → #BFE4F7 | #FFF8D6 | #9FBCCC / #5E8F7C / #2F6B4F | #5BA4C8 | #1E4D37 |
| Dusk | #2E1F5E → #F28C6B | #FFD18A | #7A5A96 / #4F3D78 / #2A2450 | #8C6BA8 | #1B1736 |
| Green (app style) | #176B5B → #A6DCCB | #FFF8E1 | #7FB3A5 / #3F8070 / #22574A | #4E9C8A | #123D33 |

A user may instead choose their **own photo** as the trip cover. It then replaces the painted landscape everywhere, with the same dark fade on top.

## 3. Home screen ("TripMate")

- **App bar:** plain title "TripMate".
- **Header card:** full width, 150 dp tall (120 dp sideways), 20 dp rounded corners.
  - It shows the green landscape, and **the sun rises once** when the app opens.
  - Bottom-left, in bold white text with a shadow:
    - "Trips: 3"
    - "Combined budget: PKR 145,000"
    - Smaller: "Now: Lahore Food Tour · Day 2 of 4" or "Next: Hunza Trip · In 12 days".
- **Hint line** in grey: "Tap a trip to see its overview, budget and bookings."
- **Trip cards**, one per trip. Order: trips happening now first, then upcoming (soonest first), then finished. Each card has:
  - **Picture banner** (120 dp): the trip's landscape or photo.
    - Top-left: a **status chip**, a rounded pill with a small icon and white bold 12 sp text:
      - "Day 2 of 4" (green, compass icon) or "Starts today"
      - "In 12 days" / "Starts tomorrow" (teal, clock icon)
      - "Finished" (grey, check icon)
    - Top-right: "⋮" button on a translucent dark circle. Menu: Bookings, Fuel estimator, Edit trip, Delete trip.
    - Bottom-left: trip name in bold white (max 2 lines).
  - **Info lines** with small grey icons:
    - 📍 destination ("Hunza and Skardu")
    - 📅 "22 Dec 2026 – 26 Dec 2026 · 5 days"
    - 👛 "Budget: PKR 80,000"
  - **Three equal tonal buttons**, icon above label: "Itinerary", "Expenses", "Packing".
  - Tapping anywhere else on the card opens the **Trip overview**.
- **FAB:** "+ New trip".
- **Empty state:** the header (Trips: 0), then:
  - A teal suitcase icon.
  - "No trips yet".
  - Grey text: "Plan where you are going, what you will do, what to pack and how much you spend, all offline."
  - A filled button: "Create your first trip".
- **Delete confirmation:** "Delete "Hunza Trip"?", with "This also deletes its itinerary, expenses, people, packing list and bookings. This cannot be undone." [Cancel] [Delete in red].

## 4. Trip overview (opened by tapping a trip card)

- **Collapsing header:** 200 dp tall (120 dp sideways).
  - It shows the trip's picture with the trip name in bold white (up to 2 lines) and a white back arrow.
  - While scrolling it shrinks into a teal app bar showing the name.
- **Cards, top to bottom:**
  1. **Details:**
     - 📍 destination, in a large font.
     - "21 Dec 2026 – 25 Dec 2026 · 5 days".
     - The status in teal bold ("In 12 days").
  2. **Budget:** rows of label (left) and value (right): Budget, Spent, then **Remaining** in bold, or **Over budget by** in red bold. After a divider: "Budget per day" and "Spent per day (average)".
  3. **Spending by category:**
     - One row per category, largest first: name on the left, "PKR 30,000 · 48%" on the right.
     - Under each row, a rounded 6 dp progress bar.
  4. **Sections list:** rows with an icon, title, grey subtitle and a "›" chevron:
     - Itinerary: "4 activities"
     - Expenses: "3 expenses · PKR 62,500"
     - People: "2 people" / "Nobody added yet"
     - Packing: "1 of 2 packed" / "No items yet"
     - Bookings: "1 booking · first: Eagle Nest, 21 Dec 2026"
     - Fuel estimator: "Work out the fuel cost of driving there"
- Counts refresh when the user comes back from a section.
- **Sideways or tablet:** the cards are arranged in **two columns**: details and budget on the left, categories and sections on the right.

## 5. Itinerary

- **App bar:** "<Trip> itinerary", with the destination as a small line under the title.
- **Layout:**
  - Activities are grouped under **day headings** in bold teal ("Day 1", "Day 2"). Days are sorted by number, so Day 2 comes before Day 10.
  - Inside a day, activities are sorted by time, with untimed ones first.
- **Card:** event icon, title, and a subtitle with the time ("9:30 AM") and notes. "⋮" menu with Edit / Delete; tap to edit.
- **FAB:** "+ Activity".
- **Empty state:** "No activities yet. Tap "Activity" to plan your first one."
- **Form "Add activity":**
  - Day (text, e.g. "Day 1")
  - Time (optional) with a time picker and a clear "×"; shows "No time set" when empty
  - Title
  - Notes

## 6. Expenses

- **App bar:** "<Trip> expenses", with a **"👥 People"** text button on the right.
- **Budget summary card:**
  - Bold "Trip budget summary".
  - Rows: Trip budget, Total spent, and Remaining (green) or "Over budget by" (red).
  - A 6 dp rounded progress bar, red when over budget.
  - When over budget: red text "You are over your trip budget."
- **"Group split" card** (only when the trip has people): subtitle "3 people · 2 split expenses", with "Who owes whom ›" on the right. Opens Balances.
- **Expense card:**
  - Receipt icon in a circle.
  - Title on the left and the **amount in bold on the right**.
  - Subtitle lines: "Food • 10 Dec 2026", "Paid by Ali · shared by 3" (or "for Sara"), then notes.
  - "⋮" menu with Edit / Delete.
- **FAB:** "+ Add expense".
- **Empty state:** "No expenses yet. Tap "Add expense"."
- **Form "Add expense":**
  - Title
  - Amount (prefix "PKR ")
  - Category dropdown: Food, Transport, Accommodation, Shopping, Activities, Other
  - Date picker row ("Date" / "10 Dec 2026" / calendar icon)
  - Notes (optional)
  - **"Paid by"** dropdown: "Not split" or a person
  - When a payer is chosen: **"Shared equally by"** with a filter chip per person (all ticked by default), and a helper line "PKR 1,000 each"
  - Error if nobody is ticked: "Choose at least one person who shares this"
  - With no people: grey tip "Tip: add people with the "People" button to split expenses."

## 7. People and Balances

- **People screen** ("<Trip> people"):
  - A card per person: circle avatar with their initial, the name, and a "⋮" menu with Rename / Remove.
  - FAB: "Add person".
  - Empty state: "No people yet. Add everyone who is sharing the costs of this trip, including yourself."
  - Name dialog: rejects empty names and duplicates ("This name is already added").
  - Trying to remove someone used in an expense shows a dialog: "Ali cannot be removed yet", explaining that they paid for or share N expenses.
- **Balances screen** ("<Trip> balances"):
  - Top card: bold "Group spending: PKR 36,000", and "2 split expenses · 1 not split (not included)".
  - **"Settle up"** section: one card per payment, "Usman pays Ali" with the amount. Or a green check card "Everyone is settled up", or "No split expenses yet".
  - **"Each person"** section: a card per person with "Paid PKR X · Share PKR Y" and a status: **"Gets back PKR X"** in green, **"Owes PKR X"** in red, or "Settled".
  - Grey footnote: "Share = each split expense divided equally among the people who share it. Net = paid − share."

## 8. Packing checklist

- **App bar:** "<Trip> packing", with a "⋮" menu: "Add common items", "Untick all" (disabled when nothing is ticked).
- **Progress card:** "3 of 10 packed" (or "All packed!") and an 8 dp rounded progress bar that turns **green** when everything is packed.
- **Items:**
  - Grouped under category headings in this order: Clothes, Toiletries, Documents, Electronics, Medicine, Other.
  - Each item is a card with a **checkbox on the left**, the name, and a "⋮" menu with Edit / Remove.
  - **Packed items are crossed out and grey.**
- **FAB:** "+ Add item".
- **Empty state:** suitcase icon, "Nothing on the packing list yet.", and an outlined button "Add common items".
- **Common items:**
  - CNIC / ID card, Cash and cards
  - Phone charger, Power bank
  - Warm jacket, Extra clothes
  - Toothbrush and toothpaste, Sunscreen
  - First aid kit, Water bottle
- **Item dialog:** Item name and a Category dropdown. Duplicates are rejected: "This item is already on the list".

## 9. Bookings

- **App bar:** "<Trip> bookings".
- **Booking card:**
  - A type icon on the left: 🏨 Hotel, 🚌 Bus, ✈️ Flight, 🚆 Train, 🚗 Car, 🎫 Other.
  - Title in medium bold.
  - A grey line: "Flight · 10 Dec 2026 · 6:40 AM".
  - **"Ref: XK9P2"** in semi-bold, with a small **copy** icon button. The snackbar then says "Reference copied".
  - Notes (address, phone number).
  - "⋮" menu with Edit / Delete.
- **Order:** dated bookings first, earliest first; undated ones last.
- **FAB:** "+ Add booking".
- **Empty state:** "No bookings yet. Save hotel, bus, flight and other booking details here so they are easy to find offline."
- **Form:**
  - Type dropdown
  - Title (hint "e.g. Serena Hotel, Daewoo to Lahore")
  - Reference / seat (optional)
  - Date (optional) and Time (optional) rows that show "Not set" or the value, with a clear "×" button
  - Notes (hint "Address, phone number, check-in time…")

## 10. Fuel estimator

- **App bar:** "Fuel estimator". Heading: "Driving to <destination>".
- **Fields:**
  - Distance one way ("km")
  - **Round trip (there and back)** switch, on by default
  - Car mileage ("km per litre", default 12)
  - Fuel price ("PKR", "per litre")
  - People sharing the cost (starts at the trip's number of people)
- The result **updates as you type**. Until the inputs are valid, grey text reads "Enter the distance, mileage and fuel price to see the cost."
- **Result card:**
  - Total distance "600 km"
  - Fuel needed "50.0 litres"
  - **Estimated cost "PKR 13,250"** in bold
  - "Each of 3 people  PKR 4,417"
  - A filled button: **"Save as expense"**, which adds a Transport expense dated on the trip's start date.

## 11. Trip form ("New trip" / "Edit trip" dialog)

- **Fields:**
  - Trip name
  - Destination
  - Start date and End date: read-only fields with a calendar icon that open date pickers
  - Budget (prefix "PKR ")
- **"Cover picture" section:**
  - A rounded 100 dp preview of the trip's landscape or chosen photo.
  - Text buttons: **"Choose photo"** (becomes "Change photo") and, when a photo is set, **"Use landscape"**.
- **Validation messages:**
  - "Enter a trip name"
  - "Pick a start date"
  - "End date cannot be before start date"
  - "Enter a valid number"
  - "Budget cannot be negative"

## 12. Animations (show them with small "before → after" frames or arrows)

- **Hero animation:** the trip's picture **grows smoothly from the card into the overview header**, and shrinks back when going back.
- **Page transitions:** fade-forward (the new screen fades in and slides slightly).
- **Lists:** cards **fade in and slide up 24 dp one after another**, 60 ms apart and 350 ms each, eased out.
- **State changes:** loading spinner → content (or empty or error) **cross-fades** in 300 ms.
- **Progress bars** (budget, packing, categories) **glide** to new values in 600 ms.
- **Packing:** ticking an item **fades in the strike-through** in 250 ms.
- **Home header:** the sun **rises once**, over 1.4 s, when the app opens.
- All animations play once and stop; nothing loops.

## 13. Sideways phone / tablet (show one landscape mockup at 800 × 360)

- Home: trip cards in **two columns**, with a shorter header (120 dp).
- Overview: a shorter picture header (120 dp) and cards in two columns.
- Text on pictures shrinks to fit instead of overflowing.

## 14. Loading / empty / error states (show a small strip of examples)

- **Loading:** centred circular spinner.
- **Error:** red error icon, the message (e.g. "Could not load trips."), and a "Retry" button.
- **Empty:** a friendly sentence telling the user exactly which button to press (the texts are listed above).

## 15. Main user flows (a final one-page diagram)

1. Home → **New trip** → fill the form (optionally choose a photo) → card appears with its status chip.
2. Tap card → **Overview** → open any section → come back, and the counts are updated.
3. Expenses → **People** → add Ali, Sara, Usman → add an expense "Paid by Ali, shared by all" → **Group split** → "Usman pays Ali PKR …".
4. Packing → **Add common items** → tick items → "All packed!" in green.
5. Fuel estimator → enter the distance and price → **Save as expense** → it appears in Expenses under Transport.

Make the mockups look like real Android screens: a status bar, Material 3 styling and the colours above. Label the important parts with small callouts.
