import 'package:flutter/material.dart';

import '../models/itinerary_item.dart';
import '../utils/trip_helpers.dart';

/// Dialog for adding or editing an itinerary activity.
/// Returns the validated [ItineraryItem] when saved, or null when cancelled.
class ActivityFormDialog extends StatefulWidget {
  final int tripId;
  final ItineraryItem? item;

  /// Pre-filled day for a new activity, e.g. the day of the last activity.
  final String defaultDay;

  const ActivityFormDialog({
    super.key,
    required this.tripId,
    this.item,
    this.defaultDay = 'Day 1',
  });

  @override
  State<ActivityFormDialog> createState() => _ActivityFormDialogState();
}

class _ActivityFormDialogState extends State<ActivityFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _day = TextEditingController(
    text: widget.item?.day ?? widget.defaultDay,
  );
  late final _title = TextEditingController(text: widget.item?.title ?? '');
  late final _notes = TextEditingController(text: widget.item?.notes ?? '');

  /// Stored "HH:mm", '' for no time, or free text kept from older versions.
  late String _time = widget.item?.time ?? '';

  @override
  void dispose() {
    for (final c in [_day, _title, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickTime() async {
    final minutes = timeToMinutes(_time);
    final picked = await showTimePicker(
      context: context,
      initialTime: minutes == null
          ? const TimeOfDay(hour: 9, minute: 0)
          : TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (picked != null) {
      setState(() => _time = toStorageTime(picked.hour, picked.minute));
    }
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      ItineraryItem(
        id: widget.item?.id,
        tripId: widget.tripId,
        day: _day.text.trim(),
        time: _time,
        title: _title.text.trim(),
        notes: _notes.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.item == null ? 'Add activity' : 'Edit activity'),
    content: Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _day,
              decoration: const InputDecoration(labelText: 'Day (e.g. Day 1)'),
              validator: (v) => validateRequired(v, 'a day'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Time (optional)'),
              subtitle: Text(
                _time.isEmpty ? 'No time set' : formatActivityTime(_time),
              ),
              onTap: _pickTime,
              trailing: _time.isEmpty
                  ? const Icon(Icons.schedule)
                  : IconButton(
                      tooltip: 'Clear time',
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() => _time = ''),
                    ),
            ),
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Activity'),
              validator: (v) => validateRequired(v, 'an activity'),
            ),
            TextFormField(
              controller: _notes,
              maxLines: 3,
              minLines: 1,
              decoration: const InputDecoration(labelText: 'Notes / place'),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}
