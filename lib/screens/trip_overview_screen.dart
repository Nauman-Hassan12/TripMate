import 'package:flutter/material.dart';

import '../database/trip_database.dart';
import '../models/trip.dart';
import '../utils/trip_helpers.dart';
import '../utils/trip_summary.dart';
import '../widgets/trip_scene.dart';
import 'balances_screen.dart';
import 'bookings_screen.dart';
import 'expenses_screen.dart';
import 'fuel_screen.dart';
import 'itinerary_screen.dart';
import 'packing_screen.dart';
import 'participants_screen.dart';
import 'trip_report_screen.dart';
import '../widgets/animations.dart';

/// One page for a trip: its dates, budget, spending by category, and a
/// link with live counts to every part of the trip. Counts are reloaded
/// each time the user comes back from one of those screens.
class TripOverviewScreen extends StatefulWidget {
  final Trip trip;

  const TripOverviewScreen({super.key, required this.trip});

  @override
  State<TripOverviewScreen> createState() => _TripOverviewScreenState();
}

class _TripOverviewScreenState extends State<TripOverviewScreen> {
  final db = TripDatabase.instance;
  TripSummary? summary;
  String? loadError;

  Trip get trip => widget.trip;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final id = trip.id!;
      final result = TripSummary.build(
        trip: trip,
        expenses: await db.getExpenses(id),
        itinerary: await db.getItems(id),
        packing: await db.getPackingItems(id),
        bookings: await db.getBookings(id),
        people: await db.getParticipants(id),
      );
      if (!mounted) return;
      setState(() {
        summary = result;
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loadError = 'Could not load the trip.\n$e');
    }
  }

  /// Opens a screen, then refreshes the counts when the user comes back.
  Future<void> open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          // Shorter picture when the phone is sideways.
          expandedHeight: MediaQuery.sizeOf(context).height < 500 ? 120 : 200,
          foregroundColor: Colors.white,
          backgroundColor: Theme.of(context).colorScheme.primary,
          actions: [
            IconButton(
              tooltip: 'Generate trip report',
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: () => open(TripReportScreen(trip: trip)),
            ),
          ],
          flexibleSpace: FlexibleSpaceBar(
            expandedTitleScale: 1.25,
            titlePadding: const EdgeInsetsDirectional.only(
              start: 56,
              end: 16,
              bottom: 14,
            ),
            title: Text(
              trip.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: sceneTitleStyle,
            ),
            // Same picture as the trip card: it grows from the card.
            background: Hero(
              tag: tripHeroTag(trip.id),
              child: TripScene(trip: trip),
            ),
          ),
        ),
        if (loadError != null)
          SliverFillRemaining(hasScrollBody: false, child: errorView())
        else if (summary == null)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CircularProgressIndicator()),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.all(12),
            sliver: SliverLayoutBuilder(
              builder: (context, box) {
                final cards = [
                  detailsCard(summary!),
                  budgetCard(summary!),
                  if (summary!.byCategory.isNotEmpty) categoryCard(summary!),
                  sectionsCard(summary!),
                  reportCard(),
                ];
                // Wide screen (phone sideways, tablet): two columns.
                if (box.crossAxisExtent >= 700) {
                  final half = (cards.length / 2).ceil();
                  Widget column(Iterable<Widget> list, int first) => Column(
                    children: [
                      for (final (i, card) in list.indexed)
                        FadeSlideIn(index: first + i, child: card),
                    ],
                  );
                  return SliverToBoxAdapter(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: column(cards.take(half), 0)),
                        const SizedBox(width: 8),
                        Expanded(child: column(cards.skip(half), half)),
                      ],
                    ),
                  );
                }
                return SliverList.list(
                  children: [
                    for (final (i, card) in cards.indexed)
                      FadeSlideIn(index: i, child: card),
                  ],
                );
              },
            ),
          ),
      ],
    ),
  );

  /// A clear button for the PDF report, at the top of the overview.
  Widget reportCard() => Card(
    color: Theme.of(context).colorScheme.primaryContainer,
    child: ListTile(
      leading: const Icon(Icons.picture_as_pdf_outlined),
      title: const Text('Generate Trip Report'),
      subtitle: const Text(
        'PDF of budget, expenses, balances, plan and bookings',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => open(TripReportScreen(trip: trip)),
    ),
  );

  Widget detailsCard(TripSummary s) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.place_outlined),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  trip.destination,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${formatTripDate(trip.startDate)} – ${formatTripDate(trip.endDate)}'
            '${s.days == null ? '' : ' · ${s.days} day${s.days == 1 ? '' : 's'}'}',
          ),
          if (tripStatus(trip, DateTime.now()) case final status?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                status.label,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget moneyRow(
    String label,
    String value, {
    Color? color,
    bool bold = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: bold ? FontWeight.bold : null,
          ),
        ),
      ],
    ),
  );

  Widget budgetCard(TripSummary s) {
    final error = Theme.of(context).colorScheme.error;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Budget', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            moneyRow('Budget', 'PKR ${formatMoney(s.budget)}'),
            moneyRow('Spent', 'PKR ${formatMoney(s.spent)}'),
            moneyRow(
              s.overBudget ? 'Over budget by' : 'Remaining',
              'PKR ${formatMoney(s.remaining.abs())}',
              color: s.overBudget ? error : null,
              bold: true,
            ),
            if (s.perDay != null) ...[
              const Divider(),
              moneyRow(
                'Budget per day',
                'PKR ${formatMoney(s.budgetPerDay!.roundToDouble())}',
              ),
              moneyRow(
                'Spent per day (average)',
                'PKR ${formatMoney(s.perDay!.roundToDouble())}',
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget categoryCard(TripSummary s) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Spending by category',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final c in s.byCategory)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(c.category)),
                      Text(
                        'PKR ${formatMoney(c.amount)} · '
                        '${(c.share * 100).round()}%',
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  AnimatedBar(value: c.share, minHeight: 6),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  Widget sectionTile(
    IconData icon,
    String title,
    String subtitle,
    Widget screen,
  ) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => open(screen),
  );

  /// "1 booking", "3 bookings"; [many] is for irregular words.
  String plural(int n, String one, [String? many]) =>
      '$n ${n == 1 ? one : (many ?? '${one}s')}';

  Widget sectionsCard(TripSummary s) {
    final first = s.firstBooking;
    return Card(
      child: Column(
        children: [
          sectionTile(
            Icons.event_note,
            'Itinerary',
            s.unscheduled == 0
                ? plural(s.activities, 'activity', 'activities')
                : '${plural(s.activities, 'activity', 'activities')} · '
                      '${s.unscheduled} not scheduled',
            ItineraryScreen(trip: trip),
          ),
          sectionTile(
            Icons.receipt_long,
            'Expenses',
            '${plural(s.expenseCount, 'expense')} · PKR ${formatMoney(s.spent)}',
            ExpensesScreen(
              tripId: trip.id!,
              tripName: trip.name,
              tripBudget: trip.budget,
            ),
          ),
          sectionTile(
            Icons.group_outlined,
            'People',
            s.people == 0
                ? 'Nobody added yet'
                : plural(s.people, 'person', 'people'),
            ParticipantsScreen(tripId: trip.id!, tripName: trip.name),
          ),
          sectionTile(Icons.balance, 'Balances', switch (s.settlePayments) {
            null => 'No split expenses yet',
            0 => 'Everyone is settled up',
            final n => '${plural(n, 'payment')} to settle up',
          }, BalancesScreen(tripId: trip.id!, tripName: trip.name)),
          sectionTile(
            Icons.luggage_outlined,
            'Packing',
            s.packingTotal == 0
                ? 'No items yet'
                : '${s.packed} of ${s.packingTotal} packed',
            PackingScreen(tripId: trip.id!, tripName: trip.name),
          ),
          sectionTile(
            Icons.confirmation_number_outlined,
            'Bookings',
            first == null
                ? plural(s.bookings, 'booking')
                : '${plural(s.bookings, 'booking')} · first: ${first.title}, '
                      '${formatTripDate(first.date)}',
            BookingsScreen(trip: trip),
          ),
          sectionTile(
            Icons.local_gas_station_outlined,
            'Fuel estimator',
            'Work out the fuel cost of driving there',
            FuelScreen(trip: trip),
          ),
        ],
      ),
    );
  }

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
              setState(() => loadError = null);
              load();
            },
            child: const Text('Retry'),
          ),
        ],
      ),
    ),
  );
}
