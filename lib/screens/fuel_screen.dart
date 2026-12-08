import 'package:flutter/material.dart';

import '../database/trip_database.dart';
import '../models/expense.dart';
import '../models/trip.dart';
import '../utils/fuel.dart';
import '../utils/trip_helpers.dart';
import '../widgets/feedback.dart';

/// Estimates the fuel cost of driving to the destination, and can save the
/// estimate to the trip's expenses (category Transport).
class FuelScreen extends StatefulWidget {
  final Trip trip;

  const FuelScreen({super.key, required this.trip});

  @override
  State<FuelScreen> createState() => _FuelScreenState();
}

class _FuelScreenState extends State<FuelScreen> {
  final _formKey = GlobalKey<FormState>();
  final _distance = TextEditingController();
  final _mileage = TextEditingController(text: '12');
  final _price = TextEditingController();
  final _people = TextEditingController(text: '1');
  bool _roundTrip = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadPeopleCount();
  }

  /// Starts "People sharing" at the number of people on the trip.
  Future<void> _loadPeopleCount() async {
    try {
      final people = await TripDatabase.instance.getParticipants(
        widget.trip.id!,
      );
      if (!mounted || people.isEmpty || _people.text != '1') return;
      setState(() => _people.text = '${people.length}');
    } catch (_) {
      // Not important: the user can type the number of people.
    }
  }

  @override
  void dispose() {
    for (final c in [_distance, _mileage, _price, _people]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The estimate for the current inputs, or null while any input is invalid.
  FuelEstimate? get _estimate {
    final invalid = [
      validatePositive(_distance.text, 'the distance'),
      validatePositive(_mileage.text, 'the mileage'),
      validatePositive(_price.text, 'the fuel price'),
    ].any((e) => e != null);
    if (invalid) return null;
    return estimateFuel(
      distanceKm: parseAmount(_distance.text)!,
      kmPerLitre: parseAmount(_mileage.text)!,
      pricePerLitre: parseAmount(_price.text)!,
      roundTrip: _roundTrip,
    );
  }

  int get _peopleCount => int.tryParse(_people.text.trim()) ?? 1;

  Future<void> _saveAsExpense() async {
    if (!_formKey.currentState!.validate()) return;
    final e = _estimate!;
    final startDate = parseStorageDate(widget.trip.startDate);
    setState(() => _saving = true);
    try {
      await TripDatabase.instance.addExpense(
        Expense(
          tripId: widget.trip.id!,
          title: 'Fuel (estimate)',
          // Whole rupees: nobody pays fuel in paisa.
          amount: e.cost.roundToDouble(),
          category: 'Transport',
          date: toStorageDate(startDate ?? DateTime.now()),
          notes:
              '${formatMoney(e.distanceKm)} km at ${_mileage.text.trim()} km/l, '
              'PKR ${_price.text.trim()}/litre',
        ),
      );
      if (!mounted) return;
      showMessage(
        context,
        'Added PKR ${formatMoney(e.cost.roundToDouble())} '
        'to expenses',
      );
    } catch (err) {
      if (!mounted) return;
      showMessage(context, 'Could not save expense: $err');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _numberField(
    TextEditingController c,
    String label,
    String? Function(String?) validator, {
    String? suffix,
    String? prefix,
    bool decimal = true,
  }) => TextFormField(
    controller: c,
    keyboardType: TextInputType.numberWithOptions(decimal: decimal),
    decoration: InputDecoration(
      labelText: label,
      suffixText: suffix,
      prefixText: prefix,
    ),
    validator: validator,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    onChanged: (_) => setState(() {}), // recalculate as the user types
  );

  @override
  Widget build(BuildContext context) {
    final estimate = _estimate;
    return Scaffold(
      appBar: AppBar(title: const Text('Fuel estimator')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Driving to ${widget.trip.destination}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            _numberField(
              _distance,
              'Distance one way',
              (v) => validatePositive(v, 'the distance'),
              suffix: 'km',
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Round trip (there and back)'),
              value: _roundTrip,
              onChanged: (v) => setState(() => _roundTrip = v),
            ),
            _numberField(
              _mileage,
              'Car mileage',
              (v) => validatePositive(v, 'the mileage'),
              suffix: 'km per litre',
            ),
            _numberField(
              _price,
              'Fuel price',
              (v) => validatePositive(v, 'the fuel price'),
              prefix: 'PKR ',
              suffix: 'per litre',
            ),
            _numberField(
              _people,
              'People sharing the cost',
              validatePeopleCount,
              decimal: false,
            ),
            const SizedBox(height: 16),
            if (estimate == null)
              const Text(
                'Enter the distance, mileage and fuel price to see the cost.',
                style: TextStyle(color: Colors.grey),
              )
            else
              _resultCard(estimate),
          ],
        ),
      ),
    );
  }

  Widget _resultCard(FuelEstimate e) {
    final people = validatePeopleCount(_people.text) == null ? _peopleCount : 1;
    Widget row(String label, String value, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(
            value,
            style: TextStyle(fontWeight: bold ? FontWeight.bold : null),
          ),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            row('Total distance', '${formatMoney(e.distanceKm)} km'),
            row('Fuel needed', '${e.litres.toStringAsFixed(1)} litres'),
            row(
              'Estimated cost',
              'PKR ${formatMoney(e.cost.roundToDouble())}',
              bold: true,
            ),
            if (people > 1)
              row(
                'Each of $people people',
                'PKR ${formatMoney(e.perPerson(people).roundToDouble())}',
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _saving ? null : _saveAsExpense,
              icon: const Icon(Icons.add_card),
              label: const Text('Save as expense'),
            ),
          ],
        ),
      ),
    );
  }
}
