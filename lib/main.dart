import 'package:flutter/material.dart';

import 'database/trip_database.dart';
import 'models/trip.dart';
import 'screens/expenses_screen.dart';
import 'screens/itinerary_screen.dart';
import 'screens/trip_form_dialog.dart';
import 'utils/trip_helpers.dart';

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

  void showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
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
      showMessage(existing == null ? 'Trip created' : 'Trip updated');
    } catch (e) {
      if (!mounted) return;
      showMessage('Could not save trip: $e');
    }
  }

  Future<void> confirmDelete(Trip t) async {
    if (t.id == null) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete "${t.name}"?'),
        content: const Text(
          'This also deletes all of its itinerary activities and expenses. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(c).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await TripDatabase.instance.delete(t.id!);
      await load();
      if (!mounted) return;
      showMessage('Trip deleted');
    } catch (e) {
      if (!mounted) return;
      showMessage('Could not delete trip: $e');
    }
  }

  Widget tripCard(Trip t) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.name,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          Text(t.destination),
          Text('${formatTripDate(t.startDate)} – ${formatTripDate(t.endDate)}'),
          Text('Budget: PKR ${formatMoney(t.budget)}'),
          Row(
            children: [
              TextButton(
                onPressed: () => openTripForm(t),
                child: const Text('Edit'),
              ),
              TextButton(
                onPressed: () => confirmDelete(t),
                child: const Text('Delete'),
              ),
              const Spacer(),
              FilledButton.tonal(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ItineraryScreen(trip: t)),
                ),
                child: const Text('Itinerary'),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ExpensesScreen(
                      tripId: t.id!,
                      tripName: t.name,
                      tripBudget: t.budget,
                    ),
                  ),
                ),
                child: const Text('Expenses'),
              ),
            ],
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
      body: busy
          ? const Center(child: CircularProgressIndicator())
          : loadError != null
          ? errorView()
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xff176b5b),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Trips: ${trips.length}\nCombined budget: PKR ${formatMoney(totalBudget)}',
                    style: const TextStyle(color: Colors.white, fontSize: 18),
                  ),
                ),
                const SizedBox(height: 16),
                if (trips.isEmpty) emptyView() else ...trips.map(tripCard),
              ],
            ),
    );
  }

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
