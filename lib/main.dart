import 'package:flutter/material.dart';

import 'database/trip_database.dart';
import 'models/trip.dart';
import 'screens/expenses_screen.dart';
import 'screens/itinerary_screen.dart';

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

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final result = await TripDatabase.instance.getTrips();
    if (!mounted) return;
    setState(() {
      trips = result;
      busy = false;
    });
  }

  String money(double x) => x
      .toStringAsFixed(0)
      .replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (m) => ',');

  Future<void> form([Trip? t]) async {
    final name = TextEditingController(text: t?.name ?? '');
    final destination = TextEditingController(text: t?.destination ?? '');
    final start = TextEditingController(text: t?.startDate ?? '');
    final end = TextEditingController(text: t?.endDate ?? '');
    final budget = TextEditingController(text: t?.budget.toString() ?? '');

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t == null ? 'New trip' : 'Edit trip'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Name')),
              TextField(
                  controller: destination,
                  decoration: const InputDecoration(labelText: 'Destination')),
              TextField(
                  controller: start,
                  decoration: const InputDecoration(labelText: 'Start date')),
              TextField(
                  controller: end,
                  decoration: const InputDecoration(labelText: 'End date')),
              TextField(
                  controller: budget,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Budget (PKR)')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Save')),
        ],
      ),
    );

    if (ok == true) {
      final value = double.tryParse(budget.text);
      if (name.text.trim().isNotEmpty &&
          destination.text.trim().isNotEmpty &&
          value != null &&
          value >= 0) {
        final trip = Trip(
          id: t?.id,
          name: name.text.trim(),
          destination: destination.text.trim(),
          startDate: start.text.trim().isEmpty ? 'Not set' : start.text.trim(),
          endDate: end.text.trim().isEmpty ? 'Not set' : end.text.trim(),
          budget: value,
        );
        if (t == null) {
          await TripDatabase.instance.add(trip);
        } else {
          await TripDatabase.instance.update(trip);
        }
        await load();
      }
    }

    for (final c in [name, destination, start, end, budget]) {
      c.dispose();
    }
  }

  Future<void> delete(Trip t) async {
    if (t.id == null) return;
    await TripDatabase.instance.delete(t.id!);
    await load();
  }

  Widget tripCard(Trip t) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.name,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              Text(t.destination),
              Text('${t.startDate} – ${t.endDate}'),
              Text('Budget: PKR ${money(t.budget)}'),
              Row(
                children: [
                  TextButton(
                      onPressed: () => form(t), child: const Text('Edit')),
                  TextButton(
                      onPressed: () => delete(t), child: const Text('Delete')),
                  const Spacer(),
                  FilledButton.tonal(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ItineraryScreen(trip: t)),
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
        onPressed: () => form(),
        icon: const Icon(Icons.add),
        label: const Text('New trip'),
      ),
      body: busy
          ? const Center(child: CircularProgressIndicator())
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
                    'Trips: ${trips.length}\nCombined budget: PKR ${money(totalBudget)}',
                    style: const TextStyle(color: Colors.white, fontSize: 18),
                  ),
                ),
                const SizedBox(height: 16),
                if (trips.isEmpty)
                  const Text('Create a trip to get started.')
                else
                  ...trips.map(tripCard),
              ],
            ),
    );
  }
}
