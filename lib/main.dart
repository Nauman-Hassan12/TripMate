import 'package:flutter/material.dart';

import 'database/trip_database.dart';
import 'models/trip.dart';
import 'screens/bookings_screen.dart';
import 'screens/expenses_screen.dart';
import 'screens/fuel_screen.dart';
import 'screens/itinerary_screen.dart';
import 'screens/packing_screen.dart';
import 'screens/trip_form_dialog.dart';
import 'screens/trip_overview_screen.dart';
import 'utils/trip_helpers.dart';
import 'widgets/feedback.dart';
import 'widgets/landscape_scene.dart';
import 'widgets/trip_scene.dart';
import 'widgets/animations.dart';

void main() => runApp(const TripMate());

class TripMate extends StatelessWidget {
  const TripMate({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'TripMate',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff176b5b)),
      // The same smooth fade-and-slide between screens on every platform.
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final p in TargetPlatform.values)
            p: const FadeForwardsPageTransitionsBuilder(),
        },
      ),
    ),
    home: const TripsHome(),
  );
}

class TripsHome extends StatefulWidget {
  const TripsHome({super.key});

  @override
  State<TripsHome> createState() => _TripsHomeState();
}

class _TripsHomeState extends State<TripsHome> {
  List<Trip> trips = [];
  bool busy = true;
  String? loadError;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await TripDatabase.instance.getTrips();
      if (!mounted) return;
      setState(() {
        trips = result;
        busy = false;
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        loadError = 'Could not load trips.\n$e';
      });
    }
  }

  Future<void> openTripForm([Trip? existing]) async {
    final trip = await showDialog<Trip>(
      context: context,
      builder: (_) => TripFormDialog(trip: existing),
    );
    if (trip == null) return;
    try {
      if (existing == null) {
        await TripDatabase.instance.add(trip);
      } else {
        await TripDatabase.instance.update(trip);
      }
      await load();
      if (!mounted) return;
      showMessage(context, existing == null ? 'Trip created' : 'Trip updated');
    } catch (e) {
      if (!mounted) return;
      showMessage(context, 'Could not save trip: $e');
    }
  }

  Future<void> confirmDelete(Trip t) async {
    if (t.id == null) return;
    final yes = await confirmDestructive(
      context,
      title: 'Delete "${t.name}"?',
      message:
          'This also deletes its itinerary, expenses, people, packing list '
          'and bookings. '
          'This cannot be undone.',
    );
    if (!yes) return;
    try {
      await TripDatabase.instance.delete(t.id!);
      await load();
      if (!mounted) return;
      showMessage(context, 'Trip deleted');
    } catch (e) {
      if (!mounted) return;
      showMessage(context, 'Could not delete trip: $e');
    }
  }

  void openItinerary(Trip t) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => ItineraryScreen(trip: t)),
  );

  void openExpenses(Trip t) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) =>
          ExpensesScreen(tripId: t.id!, tripName: t.name, tripBudget: t.budget),
    ),
  );

  void openOverview(Trip t) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => TripOverviewScreen(trip: t)),
  );

  void openBookings(Trip t) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => BookingsScreen(trip: t)),
  );

  void openFuel(Trip t) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => FuelScreen(trip: t)),
  );

  void openPacking(Trip t) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => PackingScreen(tripId: t.id!, tripName: t.name),
    ),
  );

  /// A compact button with the icon above the label, so three fit in a row
  /// on a small phone. The label shrinks instead of overflowing.
  Widget sectionButton(IconData icon, String label, VoidCallback onPressed) =>
      Expanded(
        child: FilledButton.tonal(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon),
              const SizedBox(height: 4),
              FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
            ],
          ),
        ),
      );

  Widget infoLine(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        Icon(icon, size: 16, color: Colors.grey.shade700),
        const SizedBox(width: 6),
        Expanded(child: Text(text)),
      ],
    ),
  );

  Widget tripMenu(Trip t) => PopupMenuButton<String>(
    tooltip: 'Trip options',
    iconColor: Colors.white,
    style: IconButton.styleFrom(backgroundColor: Colors.black26),
    onSelected: (v) {
      if (v == 'bookings') openBookings(t);
      if (v == 'fuel') openFuel(t);
      if (v == 'edit') openTripForm(t);
      if (v == 'delete') confirmDelete(t);
    },
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'bookings', child: Text('Bookings')),
      PopupMenuItem(value: 'fuel', child: Text('Fuel estimator')),
      PopupMenuItem(value: 'edit', child: Text('Edit trip')),
      PopupMenuItem(value: 'delete', child: Text('Delete trip')),
    ],
  );

  /// Tapping the card opens the trip overview; the buttons are shortcuts.
  Widget tripCard(Trip t) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => openOverview(t),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 120,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Hero(
                  tag: tripHeroTag(t.id),
                  child: TripScene(trip: t),
                ),
                Positioned(
                  left: 16,
                  right: 56,
                  bottom: 12,
                  child: Text(
                    t.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: sceneTitleStyle.copyWith(fontSize: 20),
                  ),
                ),
                Positioned(top: 4, right: 4, child: tripMenu(t)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                infoLine(Icons.place_outlined, t.destination),
                infoLine(
                  Icons.date_range,
                  '${formatTripDate(t.startDate)} – ${formatTripDate(t.endDate)}',
                ),
                infoLine(
                  Icons.account_balance_wallet_outlined,
                  'Budget: PKR ${formatMoney(t.budget)}',
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Row(
                    children: [
                      sectionButton(
                        Icons.event_note,
                        'Itinerary',
                        () => openItinerary(t),
                      ),
                      const SizedBox(width: 8),
                      sectionButton(
                        Icons.receipt_long,
                        'Expenses',
                        () => openExpenses(t),
                      ),
                      const SizedBox(width: 8),
                      sectionButton(
                        Icons.luggage_outlined,
                        'Packing',
                        () => openPacking(t),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final totalBudget = trips.fold<double>(0, (a, t) => a + t.budget);
    return Scaffold(
      appBar: AppBar(title: const Text('TripMate')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openTripForm(),
        icon: const Icon(Icons.add),
        label: const Text('New trip'),
      ),
      body: smoothSwitch(
        KeyedSubtree(
          key: ValueKey(
            busy
                ? 'loading'
                : loadError != null
                ? 'error'
                : 'ready',
          ),
          child: busy
              ? const Center(child: CircularProgressIndicator())
              : loadError != null
              ? errorView()
              : ListView(
                  // Extra bottom space so the last card is not hidden by the
                  // "New trip" button.
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                  children: [
                    headerCard(totalBudget),
                    const SizedBox(height: 16),
                    if (trips.isEmpty)
                      emptyView()
                    else ...[
                      const Padding(
                        padding: EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          'Tap a trip to see its overview, budget and bookings.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                      for (final (i, t) in trips.indexed)
                        FadeSlideIn(index: i, child: tripCard(t)),
                    ],
                  ],
                ),
        ),
      ),
    );
  }

  /// The green landscape at the top of the home screen, with totals.
  Widget headerCard(double totalBudget) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: SizedBox(
      height: 150,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const LandscapeScene(seed: 2201, palette: 3, animate: true),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00000000), Color(0x88000000)],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Text(
                'Trips: ${trips.length}\n'
                'Combined budget: PKR ${formatMoney(totalBudget)}',
                style: sceneTitleStyle.copyWith(fontSize: 18),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget emptyView() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 48),
    child: Column(
      children: [
        Icon(Icons.luggage_outlined, size: 64, color: Colors.grey),
        SizedBox(height: 12),
        Text('No trips yet', style: TextStyle(fontSize: 18)),
        SizedBox(height: 4),
        Text(
          'Tap "New trip" to plan your first trip.',
          style: TextStyle(color: Colors.grey),
        ),
      ],
    ),
  );

  Widget errorView() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.red),
          const SizedBox(height: 12),
          Text(loadError!, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              setState(() => busy = true);
              load();
            },
            child: const Text('Retry'),
          ),
        ],
      ),
    ),
  );
}
