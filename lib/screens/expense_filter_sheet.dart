import 'package:flutter/material.dart';

import '../models/expense.dart';
import '../models/participant.dart';
import '../models/search_filters.dart';
import '../utils/trip_helpers.dart';

/// Bottom sheet for choosing expense filters. Returns the new filter when
/// "Show results" is tapped, or null when dismissed.
class ExpenseFilterSheet extends StatefulWidget {
  final ExpenseFilter initial;
  final List<Participant> people;

  const ExpenseFilterSheet({
    super.key,
    required this.initial,
    this.people = const [],
  });

  @override
  State<ExpenseFilterSheet> createState() => _ExpenseFilterSheetState();
}

class _ExpenseFilterSheetState extends State<ExpenseFilterSheet> {
  final _formKey = GlobalKey<FormState>();
  late String? _category = widget.initial.category;
  late DatePreset _preset = widget.initial.datePreset;
  late DateTime? _from = widget.initial.from, _to = widget.initial.to;
  late int? _paidBy = widget.initial.paidBy;
  late SplitMethod? _split = widget.initial.splitMethod;
  late final _min = TextEditingController(
    text: _amountText(widget.initial.minAmount),
  );
  late final _max = TextEditingController(
    text: _amountText(widget.initial.maxAmount),
  );

  static String _amountText(double? v) => v == null ? '' : amountInputText(v);

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  String? _validateMin(String? t) {
    if ((t ?? '').trim().isEmpty) return null;
    final v = parseAmount(t!);
    if (v == null) return 'Enter a number';
    return v < 0 ? 'Cannot be negative' : null;
  }

  String? _validateMax(String? t) {
    final problem = _validateMin(t);
    if (problem != null || (t ?? '').trim().isEmpty) return problem;
    final min = parseAmount(_min.text);
    return min != null && parseAmount(t!)! < min
        ? 'Must not be below the minimum'
        : null;
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: _from != null && _to != null
          ? DateTimeRange(start: _from!, end: _to!)
          : null,
    );
    if (picked == null) return;
    setState(() {
      _preset = DatePreset.custom;
      _from = picked.start;
      _to = picked.end;
    });
  }

  void _apply() {
    if (!_formKey.currentState!.validate()) return;
    final custom = _preset == DatePreset.custom && _from != null;
    Navigator.pop(
      context,
      ExpenseFilter(
        query: widget.initial.query,
        category: _category,
        datePreset: custom || _preset != DatePreset.custom
            ? _preset
            : DatePreset.all,
        from: custom ? _from : null,
        to: custom ? _to : null,
        minAmount: _min.text.trim().isEmpty ? null : parseAmount(_min.text),
        maxAmount: _max.text.trim().isEmpty ? null : parseAmount(_max.text),
        paidBy: _paidBy,
        splitMethod: _split,
      ),
    );
  }

  void _clearAll() => setState(() {
    _category = null;
    _preset = DatePreset.all;
    _from = _to = null;
    _paidBy = null;
    _split = null;
    _min.clear();
    _max.clear();
  });

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 6),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  /// Single-choice chips where null means "all".
  Widget _choices<T>(
    List<(T?, String)> options,
    T? value,
    ValueChanged<T?> onChanged,
  ) => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      for (final (v, label) in options)
        ChoiceChip(
          label: Text(label),
          selected: value == v,
          onSelected: (_) => setState(() => onChanged(v)),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      bottom: MediaQuery.viewInsetsOf(context).bottom, // above the keyboard
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Filter expenses',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(onPressed: _clearAll, child: const Text('Clear')),
              ],
            ),
            _title('Category'),
            _choices<String>(
              [(null, 'All'), for (final c in expenseCategories) (c, c)],
              _category,
              (v) => _category = v,
            ),
            _title('Date'),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final p in DatePreset.values)
                  ChoiceChip(
                    label: Text(
                      p == DatePreset.custom && _from != null && _to != null
                          ? '${formatTripDate(toStorageDate(_from!))} – '
                                '${formatTripDate(toStorageDate(_to!))}'
                          : p.label,
                    ),
                    selected: _preset == p,
                    onSelected: (_) => p == DatePreset.custom
                        ? _pickRange()
                        : setState(() => _preset = p),
                  ),
              ],
            ),
            _title('Amount (PKR)'),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: const Key('minAmount'),
                    controller: _min,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Minimum'),
                    validator: _validateMin,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    key: const Key('maxAmount'),
                    controller: _max,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Maximum'),
                    validator: _validateMax,
                  ),
                ),
              ],
            ),
            if (widget.people.isNotEmpty) ...[
              _title('Paid by'),
              _choices<int>(
                [
                  (null, 'Anyone'),
                  for (final p in widget.people) (p.id, p.name),
                ],
                _paidBy,
                (v) => _paidBy = v,
              ),
              _title('Split method'),
              _choices<SplitMethod>(
                [
                  (null, 'All'),
                  for (final m in SplitMethod.values) (m, m.label),
                ],
                _split,
                (v) => _split = v,
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _apply,
                child: const Text('Show results'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
