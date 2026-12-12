import 'package:flutter/material.dart';

import '../models/itinerary_item.dart';
import '../models/trip.dart';
import '../utils/itinerary_dates.dart';
import '../utils/trip_helpers.dart';

/// Dialog for adding or editing an itinerary activity.
/// Returns the validated [ItineraryItem] when saved, or null when cancelled.
class ActivityFormDialog extends StatefulWidget {
  final Trip trip;
  final ItineraryItem? item;

  /// Date chosen for a new activity, e.g. the day selected on the screen.
  final DateTime? initialDate;

  const ActivityFormDialog({
    super.key,
    required this.trip,
    this.item,
    this.initialDate,
  });

  @override
  State<ActivityFormDialog> createState() => _ActivityFormDialogState();
}

class _ActivityFormDialogState extends State<ActivityFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.item?.title ?? '');
  late final _location = TextEditingController(
    text: widget.item?.location ?? '',
  );
  late final _notes = TextEditingController(text: widget.item?.notes ?? '');

  /// The trip's dates; the date picker only offers these. Empty for an
  /// older trip without proper dates, which may then use any date.
  late final _dates = tripDates(widget.trip.startDate, widget.trip.endDate);

  /// Null until chosen (e.g. an older activity that is not scheduled).
  late DateTime? _date = widget.item != null
      ? parseStorageDate(widget.item!.date)
      : widget.initialDate ?? (_dates.isEmpty ? null : _dates.first);

  /// Stored "HH:mm", '' for no time, or free text kept from older versions.
  late String _time = widget.item?.time ?? '';
  late String _endTime = widget.item?.endTime ?? '';

  @override
  void dispose() {
    for (final c in [_title, _location, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _inTrip(DateTime d) =>
      _dates.isEmpty || (!d.isBefore(_dates.first) && !d.isAfter(_dates.last));

  Future<void> _pickDate(FormFieldState<void> field) async {
    final first = _dates.isEmpty ? DateTime(2000) : _dates.first;
    final last = _dates.isEmpty ? DateTime(2100) : _dates.last;
    final current = _date;
    final picked = await showDatePicker(
      context: context,
      initialDate: current != null && _inTrip(current) ? current : first,
      firstDate: first,
      lastDate: last,
      helpText: _dates.isEmpty ? 'Activity date' : 'Pick a day of the trip',
    );
    if (picked == null) return;
    setState(() => _date = picked);
    field.didChange(null);
    if (field.hasError) field.validate();
  }

  Future<void> _pickTime({required bool end}) async {
    final minutes =
        timeToMinutes(end ? _endTime : _time) ??
        (end ? timeToMinutes(_time) : null);
    final picked = await showTimePicker(
      context: context,
      initialTime: minutes == null
          ? const TimeOfDay(hour: 9, minute: 0)
          : TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (picked == null) return;
    setState(() {
      final text = toStorageTime(picked.hour, picked.minute);
      end ? _endTime = text : _time = text;
    });
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final date = toStorageDate(_date!);
    Navigator.pop(
      context,
      ItineraryItem(
        id: widget.item?.id,
        tripId: widget.trip.id!,
        day: dayLabelFor(date, widget.trip),
        date: date,
        time: _time,
        endTime: _endTime,
        title: _title.text.trim(),
        location: _location.text.trim(),
        notes: _notes.text.trim(),
      ),
    );
  }

  Widget _timeTile({required bool end}) {
    final value = end ? _endTime : _time;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(end ? 'End time (optional)' : 'Start time (optional)'),
      subtitle: Text(value.isEmpty ? 'No time set' : formatActivityTime(value)),
      onTap: () => _pickTime(end: end),
      trailing: value.isEmpty
          ? const Icon(Icons.schedule)
          : IconButton(
              tooltip: end ? 'Clear end time' : 'Clear time',
              icon: const Icon(Icons.clear),
              onPressed: () => setState(() => end ? _endTime = '' : _time = ''),
            ),
    );
  }

  /// "Tuesday, 22 December · Day 1", or "Not scheduled".
  String _dateText() {
    if (_date == null) return 'Not scheduled';
    final day = dayLabelFor(toStorageDate(_date!), widget.trip);
    return '${formatDayHeading(_date!)}${day.isEmpty ? '' : ' · $day'}';
  }

  Widget _errorLine(String text) => Text(
    text,
    style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12),
  );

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
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Activity'),
              validator: (v) => validateRequired(v, 'an activity'),
            ),
            FormField<void>(
              validator: (_) => _date == null
                  ? 'Pick a date'
                  : _inTrip(_date!)
                  ? null
                  : 'Pick a date within the trip',
              builder: (field) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Date'),
                    subtitle: Text(_dateText()),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () => _pickDate(field),
                  ),
                  if (field.errorText != null) _errorLine(field.errorText!),
                ],
              ),
            ),
            _timeTile(end: false),
            FormField<void>(
              validator: (_) => validateEndTime(_time, _endTime),
              builder: (field) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _timeTile(end: true),
                  if (field.errorText != null) _errorLine(field.errorText!),
                ],
              ),
            ),
            TextFormField(
              controller: _location,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Location (optional)',
              ),
            ),
            TextFormField(
              controller: _notes,
              maxLines: 3,
              minLines: 1,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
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
