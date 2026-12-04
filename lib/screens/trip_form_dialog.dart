import 'package:flutter/material.dart';

import '../models/trip.dart';
import '../utils/trip_helpers.dart';

/// Dialog for creating or editing a trip.
/// Returns the validated [Trip] when saved, or null when cancelled.
class TripFormDialog extends StatefulWidget {
  final Trip? trip;

  const TripFormDialog({super.key, this.trip});

  @override
  State<TripFormDialog> createState() => _TripFormDialogState();
}

class _TripFormDialogState extends State<TripFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _destination;
  late final TextEditingController _budget;
  final _startText = TextEditingController();
  final _endText = TextEditingController();
  DateTime? _start;
  DateTime? _end;

  bool get _isEditing => widget.trip != null;

  @override
  void initState() {
    super.initState();
    final t = widget.trip;
    _name = TextEditingController(text: t?.name ?? '');
    _destination = TextEditingController(text: t?.destination ?? '');
    _budget = TextEditingController(
      text: t == null ? '' : t.budget.toStringAsFixed(0),
    );
    if (t != null) {
      _setStart(parseStorageDate(t.startDate));
      _setEnd(parseStorageDate(t.endDate));
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _destination, _budget, _startText, _endText]) {
      c.dispose();
    }
    super.dispose();
  }

  void _setStart(DateTime? date) {
    _start = date;
    _startText.text = date == null ? '' : formatTripDate(toStorageDate(date));
  }

  void _setEnd(DateTime? date) {
    _end = date;
    _endText.text = date == null ? '' : formatTripDate(toStorageDate(date));
  }

  Future<void> _pickDate({required bool isStart}) async {
    final current = isStart ? _start : _end;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? _start ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() => isStart ? _setStart(picked) : _setEnd(picked));
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      Trip(
        id: widget.trip?.id,
        name: _name.text.trim(),
        destination: _destination.text.trim(),
        startDate: toStorageDate(_start!),
        endDate: toStorageDate(_end!),
        budget: parseAmount(_budget.text)!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_isEditing ? 'Edit trip' : 'New trip'),
    content: Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Trip name'),
              textCapitalization: TextCapitalization.sentences,
              validator: (v) => validateRequired(v, 'a trip name'),
            ),
            TextFormField(
              controller: _destination,
              decoration: const InputDecoration(labelText: 'Destination'),
              textCapitalization: TextCapitalization.words,
              validator: (v) => validateRequired(v, 'a destination'),
            ),
            TextFormField(
              key: const Key('startDateField'),
              controller: _startText,
              readOnly: true,
              decoration: const InputDecoration(
                labelText: 'Start date',
                suffixIcon: Icon(Icons.calendar_today),
              ),
              onTap: () => _pickDate(isStart: true),
              validator: (_) => _start == null ? 'Pick a start date' : null,
            ),
            TextFormField(
              key: const Key('endDateField'),
              controller: _endText,
              readOnly: true,
              decoration: const InputDecoration(
                labelText: 'End date',
                suffixIcon: Icon(Icons.calendar_today),
              ),
              onTap: () => _pickDate(isStart: false),
              validator: (_) => validateEndDate(_start, _end),
            ),
            TextFormField(
              controller: _budget,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Budget',
                prefixText: 'PKR ',
              ),
              validator: validateBudget,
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
