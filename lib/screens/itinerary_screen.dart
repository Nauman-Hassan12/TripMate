import 'package:flutter/material.dart';

import '../database/trip_database.dart';
import '../models/itinerary_item.dart';
import '../models/trip.dart';
import '../utils/trip_helpers.dart';
import '../widgets/feedback.dart';
import 'activity_form_dialog.dart';
import '../widgets/animations.dart';

class ItineraryScreen extends StatefulWidget {
  final Trip trip;

  const ItineraryScreen({super.key, required this.trip});

  @override
  State<ItineraryScreen> createState() => _ItineraryScreenState();
}

class _ItineraryScreenState extends State<ItineraryScreen> {
  final db = TripDatabase.instance;
  List<ItineraryItem> items = [];
  bool loading = true;
  String? loadError;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await db.getItems(widget.trip.id!);
      result.sort((a, b) {
        final byDay = compareDayLabels(a.day, b.day);
        return byDay != 0 ? byDay : compareActivityTimes(a.time, b.time);
      });
      if (!mounted) return;
      setState(() {
        items = result;
        loading = false;
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = 'Could not load activities.\n$e';
      });
    }
  }

  Future<void> openForm([ItineraryItem? old]) async {
    final item = await showDialog<ItineraryItem>(
      context: context,
      builder: (_) => ActivityFormDialog(
        tripId: widget.trip.id!,
        item: old,
        defaultDay: items.isEmpty ? 'Day 1' : items.last.day,
      ),
    );
    if (item == null) return;
    try {
      if (old == null) {
        await db.addItem(item);
      } else {
        await db.updateItem(item);
      }
      await load();
      if (mounted) {
        showMessage(
          context,
          old == null ? 'Activity added' : 'Activity updated',
        );
      }
    } catch (e) {
      if (mounted) showMessage(context, 'Could not save activity: $e');
    }
  }

  Future<void> remove(ItineraryItem i) async {
    if (i.id == null) return;
    final yes = await confirmDestructive(
      context,
      title: 'Delete "${i.title}"?',
    );
    if (!yes) return;
    try {
      await db.deleteItem(i.id!);
      await load();
      if (mounted) showMessage(context, 'Activity deleted');
    } catch (e) {
      if (mounted) showMessage(context, 'Could not delete activity: $e');
    }
  }

  Widget dayHeader(String day) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
    child: Text(
      day,
      style: TextStyle(
        fontWeight: FontWeight.bold,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );

  Widget itemCard(ItineraryItem i) => Card(
    child: ListTile(
      leading: const Icon(Icons.event_note),
      title: Text(i.title),
      subtitle: Text(
        [
          if (i.time.isNotEmpty) formatActivityTime(i.time),
          if (i.notes.isNotEmpty) i.notes,
        ].join('\n'),
      ),
      trailing: PopupMenuButton<String>(
        tooltip: 'Activity options',
        onSelected: (v) {
          if (v == 'edit') openForm(i);
          if (v == 'delete') remove(i);
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Edit')),
          PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      ),
      onTap: () => openForm(i),
    ),
  );

  /// Cards grouped under a heading for each day ("Day 1", "Day 2", ...).
  List<Widget> groupedByDay() {
    final widgets = <Widget>[];
    String? currentDay;
    for (final i in items) {
      if (i.day != currentDay) {
        currentDay = i.day;
        widgets.add(dayHeader(i.day));
      }
      widgets.add(itemCard(i));
    }
    return widgets;
  }

  Widget body() {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    if (items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No activities yet.\nTap "Activity" to plan your first one.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
      children: [
        for (final (i, w) in groupedByDay().indexed)
          FadeSlideIn(index: i, child: w),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${widget.trip.name} itinerary'),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(20),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(widget.trip.destination),
        ),
      ),
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => openForm(),
      icon: const Icon(Icons.add),
      label: const Text('Activity'),
    ),
    body: smoothSwitch(
      KeyedSubtree(
        key: ValueKey(
          loading
              ? 'loading'
              : loadError != null
              ? 'error'
              : 'ready',
        ),
        child: body(),
      ),
    ),
  );
}
