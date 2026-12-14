import 'package:flutter/material.dart';

import 'database/trip_database.dart';
import 'models/itinerary_item.dart';
import 'models/trip.dart';
import 'screens/bookings_screen.dart';
import 'screens/expenses_screen.dart';
import 'screens/fuel_screen.dart';
import 'screens/itinerary_screen.dart';
import 'screens/packing_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/trip_form_dialog.dart';
import 'screens/trip_overview_screen.dart';
import 'screens/trip_report_screen.dart';
import 'utils/itinerary_dates.dart';
import 'utils/photo_store.dart';
import 'utils/trip_helpers.dart';
import 'utils/trip_summary.dart';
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
        // Trips happening now first, then upcoming, then finished.
        final today = DateTime.now();
        trips = result..sort((a, b) => compareTripsForHome(a, b, today));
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
    // New dates may leave planned activities outside the trip: ask first.
    var unschedule = <int>[];
    if (existing != null &&
        (existing.startDate != trip.startDate ||
            existing.endDate != trip.endDate)) {
      try {
        final items = await TripDatabase.instance.getItems(existing.id!);
        final outside = activitiesOutside(items, trip.startDate, trip.endDate);
        if (outside.isNotEmpty) {
          if (!mounted || !await confirmUnschedule(outside)) return;
          unschedule = [for (final i in outside) i.id!];
        }
      } catch (e) {
        if (mounted) showMessage(context, 'Could not check activities: $e');
        return;
      }
    }
    try {
      // Copy a newly chosen photo into the app's folder before saving.
      final saved = trip.photoPath == null
          ? trip
          : trip.withPhoto(await PhotoStore.keep(trip.photoPath!));
      if (existing == null) {
        await TripDatabase.instance.add(saved);
      } else {
        await TripDatabase.instance.update(saved, unschedule: unschedule);
      }
      // The old photo is deleted only after the trip was saved.
      if (existing?.photoPath != saved.photoPath) {
        await PhotoStore.remove(existing?.photoPath);
      }
      await load();
      if (!mounted) return;
      showMessage(context, existing == null ? 'Trip created' : 'Trip updated');
    } catch (e) {
      if (!mounted) return;
      showMessage(context, 'Could not save trip: $e');
    }
  }

  /// Lists activities that fall outside a trip's new dates. Returns true
  /// to save anyway and move them to "Not scheduled" (nothing is deleted).
  Future<bool> confirmUnschedule(List<ItineraryItem> outside) async {
    final shown = outside.take(5).toList();
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          outside.length == 1
              ? '1 activity is outside the new dates'
              : '${outside.length} activities are outside the new dates',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final i in shown)
                Text('• ${i.title} (${formatTripDate(i.date)})'),
              if (outside.length > shown.length)
                Text('• and ${outside.length - shown.length} more'),
              const SizedBox(height: 12),
              const Text(
                'If you save, they move to "Not scheduled" in the itinerary '
                'so you can give them new dates. Nothing is deleted.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save and unschedule'),
          ),
        ],
      ),
    );
    return yes ?? false;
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
      await PhotoStore.remove(t.photoPath);
      await load();
      if (!mounted) return;
      showMessage(context, 'Trip deleted');
    } catch (e) {
      if (!mounted) return;
      showMessage(context, 'Could not delete trip: $e');
    }
  }

  /// Settings (backup and restore). Reloads the trips after a restore.
  Future<void> openSettings() async {
    final restored = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
    if (restored == true) await load();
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
      if (v == 'report') {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => TripReportScreen(trip: t)),
        );
      }
      if (v == 'edit') openTripForm(t);
      if (v == 'delete') confirmDelete(t);
    },
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'bookings', child: Text('Bookings')),
      PopupMenuItem(value: 'fuel', child: Text('Fuel estimator')),
      PopupMenuItem(value: 'report', child: Text('Trip report (PDF)')),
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
                Positioned(top: 10, left: 12, child: statusChip(t)),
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
                  '${formatTripDate(t.startDate)} – ${formatTripDate(t.endDate)}'
                  '${lengthText(t)}',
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

  /// " · 5 days", or "" when the dates are not set.
  String lengthText(Trip t) {
    final days = tripDays(t.startDate, t.endDate);
    return days == null ? '' : ' · $days day${days == 1 ? '' : 's'}';
  }

  /// A small coloured label on the trip picture: "In 12 days",
  /// "Day 2 of 4", "Finished". Nothing when the dates are not set.
  Widget statusChip(Trip t) {
    final status = tripStatus(t, DateTime.now());
    if (status == null) return const SizedBox.shrink();
    final (color, icon) = switch (status.phase) {
      TripPhase.ongoing => (const Color(0xff2e7d32), Icons.explore),
      TripPhase.upcoming => (const Color(0xff176b5b), Icons.schedule),
      TripPhase.finished => (const Color(0xff616161), Icons.check_circle),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 4),
            Text(
              status.label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One column on a phone held upright; two when there is room
  /// (phone turned sideways, or a tablet).
  Widget tripList(double width) {
    final columns = width >= 640 ? 2 : 1;
    const gap = 8.0;
    final cardWidth = (width - 32 - gap * (columns - 1)) / columns;
    return Wrap(
      spacing: gap,
      children: [
        for (final (i, t) in trips.indexed)
          SizedBox(
            width: cardWidth,
            child: FadeSlideIn(index: i, child: tripCard(t)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalBudget = trips.fold<double>(0, (a, t) => a + t.budget);
    return Scaffold(
      appBar: AppBar(
        title: const Text('TripMate'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: openSettings,
          ),
        ],
      ),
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
              : LayoutBuilder(
                  builder: (context, box) => ListView(
                    // Extra bottom space so the last card is not hidden by the
                    // "New trip" button.
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                    children: [
                      headerCard(totalBudget, wide: box.maxWidth >= 640),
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
                        tripList(box.maxWidth),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  /// The green landscape at the top of the home screen, with totals.
  Widget headerCard(double totalBudget, {bool wide = false}) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: SizedBox(
      height: wide ? 120 : 150,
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
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            // Shrinks the text a little if the header is short (sideways).
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Trips: ${trips.length}\n'
                    'Combined budget: PKR ${formatMoney(totalBudget)}',
                    style: sceneTitleStyle.copyWith(fontSize: 18),
                  ),
                  if (nextTripText() case final next?)
                    Text(
                      next,
                      style: sceneTitleStyle.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );

  /// "Next: Hunza trip · In 12 days" for the first trip that is not
  /// finished, so the most useful trip is mentioned on the header.
  String? nextTripText() {
    final today = DateTime.now();
    for (final t in trips) {
      final status = tripStatus(t, today);
      if (status != null && status.phase != TripPhase.finished) {
        return status.phase == TripPhase.ongoing
            ? 'Now: ${t.name} · ${status.label}'
            : 'Next: ${t.name} · ${status.label}';
      }
    }
    return null;
  }

  Widget emptyView() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
    child: Column(
      children: [
        Icon(
          Icons.luggage_outlined,
          size: 64,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 12),
        const Text('No trips yet', style: TextStyle(fontSize: 20)),
        const SizedBox(height: 6),
        const Text(
          'Plan where you are going, what you will do, what to pack '
          'and how much you spend, all offline.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => openTripForm(),
          icon: const Icon(Icons.add_location_alt_outlined),
          label: const Text('Create your first trip'),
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
