import 'package:flutter/material.dart';

void main() => runApp(const TripMateApp());

class TripMateApp extends StatelessWidget {
  const TripMateApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TripMate',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B5B)),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF5F7F6),
        fontFamily: 'Roboto',
      ),
      home: const HomeScreen(),
    );
  }
}

class Trip {
  Trip(this.name, this.destination, this.dates, this.budget, this.spent, this.icon);
  final String name, destination, dates;
  final double budget, spent;
  final IconData icon;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int selectedTab = 0;
  final List<Trip> trips = [
    Trip('Northern Escape', 'Hunza, Pakistan', '12–18 Dec 2026', 85000, 32750, Icons.landscape_rounded),
    Trip('Weekend Getaway', 'Murree, Pakistan', '24–26 Jan 2027', 35000, 8200, Icons.park_rounded),
  ];

  Future<void> addTrip() async {
    final nameController = TextEditingController();
    final destinationController = TextEditingController();
    final budgetController = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create a trip'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Trip name')),
            TextField(controller: destinationController, decoration: const InputDecoration(labelText: 'Destination')),
            TextField(controller: budgetController, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Budget (PKR)')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Create')),
        ],
      ),
    );
    if (result == true && nameController.text.trim().isNotEmpty && destinationController.text.trim().isNotEmpty) {
      setState(() => trips.insert(0, Trip(
        nameController.text.trim(), destinationController.text.trim(), 'Dates not set',
        double.tryParse(budgetController.text) ?? 0, 0, Icons.flight_takeoff_rounded,
      )));
    }
    nameController.dispose(); destinationController.dispose(); budgetController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F7F6),
        title: const Row(children: [
          Icon(Icons.travel_explore_rounded, color: Color(0xFF176B5B)),
          SizedBox(width: 10),
          Text('TripMate', style: TextStyle(fontWeight: FontWeight.bold)),
        ]),
        actions: [
          IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none_rounded)),
          const SizedBox(width: 8),
        ],
      ),
      body: selectedTab == 0 ? dashboard() : otherTab(),
      floatingActionButton: selectedTab == 0 || selectedTab == 1
          ? FloatingActionButton.extended(onPressed: addTrip, icon: const Icon(Icons.add), label: const Text('New trip'))
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedTab,
        onDestinationSelected: (index) => setState(() => selectedTab = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Trips'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Expenses'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }

  Widget dashboard() {
    final totalBudget = trips.fold<double>(0, (sum, trip) => sum + trip.budget);
    final totalSpent = trips.fold<double>(0, (sum, trip) => sum + trip.spent);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF176B5B), Color(0xFF124C43)]),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('YOUR NEXT ADVENTURE', style: TextStyle(color: Colors.white70, letterSpacing: 1.2, fontSize: 11, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            const Text('Make every trip\ncount.', style: TextStyle(color: Colors.white, fontSize: 29, height: 1.15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 18),
            FilledButton.tonal(onPressed: addTrip, style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF176B5B)),
              child: const Text('Plan a trip')),
          ]),
        ),
        const SizedBox(height: 24),
        Row(children: [
          Expanded(child: summaryCard('Total budget', 'PKR ${compact(totalBudget)}', Icons.account_balance_wallet_outlined)),
          const SizedBox(width: 12),
          Expanded(child: summaryCard('Total spent', 'PKR ${compact(totalSpent)}', Icons.payments_outlined)),
        ]),
        const SizedBox(height: 26),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Your trips', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          Text('${trips.length} trips', style: const TextStyle(color: Colors.grey)),
        ]),
        const SizedBox(height: 12),
        if (trips.isEmpty)
          const Padding(padding: EdgeInsets.all(20), child: Text('Your trips will appear here. Start planning your next adventure!'))
        else
          ...trips.map(tripCard),
        const SizedBox(height: 20),
        const Text('Quick tools', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Row(children: [
          quickTool(Icons.calculate_outlined, 'Fuel calculator'),
          const SizedBox(width: 12),
          quickTool(Icons.checklist_rounded, 'Packing list'),
          const SizedBox(width: 12),
          quickTool(Icons.people_alt_outlined, 'Split expenses'),
        ]),
      ],
    );
  }

  Widget summaryCard(String title, String value, IconData icon) => Container(
    padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: const Color(0xFF176B5B)),
      const SizedBox(height: 12), Text(title, style: const TextStyle(color: Colors.grey)),
      const SizedBox(height: 5), Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
    ]),
  );

  Widget tripCard(Trip trip) {
    final progress = trip.budget <= 0 ? 0.0 : (trip.spent / trip.budget).clamp(0.0, 1.0);
    return Container(
      margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 52, height: 52, decoration: BoxDecoration(color: const Color(0xFFE2F1EC), borderRadius: BorderRadius.circular(15)),
            child: Icon(trip.icon, color: const Color(0xFF176B5B), size: 26)),
          const SizedBox(width: 13),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(trip.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 3), Text(trip.destination, style: const TextStyle(color: Colors.grey)),
          ])),
          const Icon(Icons.more_horiz, color: Colors.grey),
        ]),
        const SizedBox(height: 12),
        Row(children: [const Icon(Icons.calendar_today_outlined, size: 15, color: Colors.grey), const SizedBox(width: 6), Text(trip.dates, style: const TextStyle(color: Colors.grey))]),
        const SizedBox(height: 15),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Budget progress', style: TextStyle(fontWeight: FontWeight.w600)),
          Text('${(progress * 100).round()}%', style: const TextStyle(color: Color(0xFF176B5B), fontWeight: FontWeight.bold)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(value: progress, minHeight: 8, backgroundColor: const Color(0xFFE9EFED), color: const Color(0xFF176B5B))),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Spent: PKR ${compact(trip.spent)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
          Text('Limit: PKR ${compact(trip.budget)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
        ]),
      ]),
    );
  }

  Widget quickTool(IconData icon, String label) => Expanded(child: Container(
    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
    child: Column(children: [Icon(icon, color: const Color(0xFF176B5B)), const SizedBox(height: 8), Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))]),
  ));

  Widget otherTab() {
    final titles = ['Your trips', 'Expenses', 'Profile'];
    final index = selectedTab - 1;
    if (selectedTab == 1) return ListView(padding: const EdgeInsets.all(20), children: [Text(titles[index], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)), const SizedBox(height: 12), ...trips.map(tripCard)]);
    if (selectedTab == 2) return const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.receipt_long, size: 56, color: Color(0xFF176B5B)), SizedBox(height: 12), Text('Expense tracking', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)), Text('Expense tools are coming next.')]));
    return const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.person_outline, size: 56, color: Color(0xFF176B5B)), SizedBox(height: 12), Text('Your profile', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)), Text('TripMate profile settings will live here.')]));
  }

  String compact(double value) {
    if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
    return value.toStringAsFixed(0);
  }
}
