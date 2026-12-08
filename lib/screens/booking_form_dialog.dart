import 'package:flutter/material.dart';

import '../models/booking.dart';
import '../utils/trip_helpers.dart';

/// Adds or edits a booking. Returns the validated [Booking], or null if
/// cancelled. The date and time are optional.
class BookingFormDialog extends StatefulWidget {
  final int tripId;
  final Booking? booking;

  /// Date the date picker opens on when no date is set (the trip start).
  final DateTime? suggestedDate;

  const BookingFormDialog({
    super.key,
    required this.tripId,
    this.booking,
    this.suggestedDate,
  });

  @override
  State<BookingFormDialog> createState() => _BookingFormDialogState();
}

class _BookingFormDialogState extends State<BookingFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.booking?.title ?? '');
  late final _reference = TextEditingController(
    text: widget.booking?.reference ?? '',
  );
  late final _notes = TextEditingController(text: widget.booking?.notes ?? '');
  late String _type = bookingTypes.contains(widget.booking?.type)
      ? widget.booking!.type
      : bookingTypes.first;
  late String _date = widget.booking?.date ?? '';
  late String _time = widget.booking?.time ?? '';

  @override
  void dispose() {
    for (final c in [_title, _reference, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate:
          parseStorageDate(_date) ?? widget.suggestedDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = toStorageDate(picked));
  }

  Future<void> _pickTime() async {
    final minutes = timeToMinutes(_time);
    final picked = await showTimePicker(
      context: context,
      initialTime: minutes == null
          ? const TimeOfDay(hour: 12, minute: 0)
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
      Booking(
        id: widget.booking?.id,
        tripId: widget.tripId,
        type: _type,
        title: _title.text.trim(),
        reference: _reference.text.trim(),
        date: _date,
        time: _time,
        notes: _notes.text.trim(),
      ),
    );
  }

  /// A tappable row for an optional date or time, with a clear button.
  Widget _optionalRow({
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback onTap,
    required VoidCallback onClear,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: Text(value),
    onTap: onTap,
    trailing: value == 'Not set'
        ? Icon(icon)
        : IconButton(
            tooltip: 'Clear ${label.split(' ').first.toLowerCase()}',
            icon: const Icon(Icons.clear),
            onPressed: onClear,
          ),
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.booking == null ? 'Add booking' : 'Edit booking'),
    content: Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [
                for (final t in bookingTypes)
                  DropdownMenuItem(value: t, child: Text(t)),
              ],
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Title',
                hintText: 'e.g. Serena Hotel, Daewoo to Lahore',
              ),
              validator: (v) => validateRequired(v, 'a title'),
            ),
            TextFormField(
              controller: _reference,
              decoration: const InputDecoration(
                labelText: 'Reference / seat (optional)',
              ),
            ),
            _optionalRow(
              label: 'Date (optional)',
              value: _date.isEmpty ? 'Not set' : formatTripDate(_date),
              icon: Icons.calendar_today,
              onTap: _pickDate,
              onClear: () => setState(() => _date = ''),
            ),
            _optionalRow(
              label: 'Time (optional)',
              value: _time.isEmpty ? 'Not set' : formatActivityTime(_time),
              icon: Icons.schedule,
              onTap: _pickTime,
              onClear: () => setState(() => _time = ''),
            ),
            TextFormField(
              controller: _notes,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                hintText: 'Address, phone number, check-in time…',
              ),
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
