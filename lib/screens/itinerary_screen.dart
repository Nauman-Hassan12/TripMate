import 'package:flutter/material.dart';

import '../database/trip_database.dart';
import '../models/itinerary_item.dart';
import '../models/trip.dart';
import '../utils/trip_helpers.dart';

class ItineraryScreen extends StatefulWidget {
  final Trip trip;

  const ItineraryScreen({super.key, required this.trip});

  @override
  State<ItineraryScreen> createState() => _ItineraryScreenState();
}

class _ItineraryScreenState extends State<ItineraryScreen> {
  List<ItineraryItem> items = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final result = await TripDatabase.instance.getItems(widget.trip.id!);
    result.sort((a, b) {
      final byDay = compareDayLabels(a.day, b.day);
      return byDay != 0 ? byDay : a.time.compareTo(b.time);
    });
    if (!mounted) return;
    setState(() {
      items = result;
      loading = false;
    });
  }

  Future<void> edit({ItineraryItem? old}) async {
    final day = TextEditingController(text: old?.day ?? 'Day 1');
    final time = TextEditingController(text: old?.time ?? '');
    final title = TextEditingController(text: old?.title ?? '');
    final notes = TextEditingController(text: old?.notes ?? '');

    final formKey = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(old == null ? 'Add activity' : 'Edit activity'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: day,
                  decoration: const InputDecoration(
                    labelText: 'Day (e.g. Day 1)',
                  ),
                  validator: (v) => validateRequired(v, 'a day'),
                ),
                TextFormField(
                  controller: time,
                  decoration: const InputDecoration(
                    labelText: 'Time (optional, e.g. 10:30 AM)',
                  ),
                ),
                TextFormField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'Activity'),
                  validator: (v) => validateRequired(v, 'an activity'),
                ),
                TextFormField(
                  controller: notes,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Notes / place'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(c, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (ok == true) {
      final item = ItineraryItem(
        id: old?.id,
        tripId: widget.trip.id!,
        day: day.text.trim(),
        time: time.text.trim(),
        title: title.text.trim(),
        notes: notes.text.trim(),
      );
      if (old == null) {
        await TripDatabase.instance.addItem(item);
      } else {
        await TripDatabase.instance.updateItem(item);
      }
      await load();
    }

    for (final c in [day, time, title, notes]) {
      c.dispose();
    }
  }

  Future<void> remove(ItineraryItem i) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete activity?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes == true && i.id != null) {
      await TripDatabase.instance.deleteItem(i.id!);
      await load();
    }
  }

  Widget itemCard(ItineraryItem i) => Card(
    child: ListTile(
      leading: const Icon(Icons.event_note),
      title: Text(i.title),
      subtitle: Text(
        '${i.day}${i.time.isNotEmpty ? ' • ${i.time}' : ''}\n${i.notes}',
      ),
      isThreeLine: true,
      trailing: PopupMenuButton<String>(
        onSelected: (v) {
          if (v == 'edit') edit(old: i);
          if (v == 'delete') remove(i);
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Edit')),
          PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${widget.trip.name} itinerary')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => edit(),
      icon: const Icon(Icons.add),
      label: const Text('Activity'),
    ),
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : items.isEmpty
        ? const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No itinerary activities yet. Add your first activity.',
                textAlign: TextAlign.center,
              ),
            ),
          )
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                widget.trip.destination,
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 10),
              ...items.map(itemCard),
            ],
          ),
  );
}
