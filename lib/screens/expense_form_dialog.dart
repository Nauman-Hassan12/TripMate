import 'package:flutter/material.dart';

import '../models/expense.dart';
import '../models/participant.dart';
import '../utils/trip_helpers.dart';

/// Dialog for adding or editing an expense.
/// Returns the validated [Expense] when saved, or null when cancelled.
/// The caller saves it to the database.
class ExpenseFormDialog extends StatefulWidget {
  final int tripId;
  final Expense? expense;

  /// The trip's people. When empty, the split section is not shown.
  final List<Participant> people;

  const ExpenseFormDialog({
    super.key,
    required this.tripId,
    this.expense,
    this.people = const [],
  });

  @override
  State<ExpenseFormDialog> createState() => _ExpenseFormDialogState();
}

class _ExpenseFormDialogState extends State<ExpenseFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.expense?.title ?? '');
  late final _amount = TextEditingController(
    text: widget.expense == null ? '' : amountInputText(widget.expense!.amount),
  );
  late final _notes = TextEditingController(text: widget.expense?.notes ?? '');
  late String _category = widget.expense?.category ?? expenseCategories.first;
  late DateTime _date =
      parseStorageDate(widget.expense?.date ?? '') ?? DateTime.now();

  /// Who paid (participant id), or null for "not split".
  late int? _paidBy = widget.expense?.paidBy;

  /// Who shares the cost. A new or unsplit expense starts with everyone
  /// ticked, which is the most common case for a group trip.
  late final Set<int> _shared = (widget.expense?.isSplit ?? false)
      ? widget.expense!.sharedWith.toSet()
      : widget.people.map((p) => p.id!).toSet();

  /// An older expense may use a category that is not in the current list;
  /// keep it selectable so the dropdown does not crash.
  List<String> get _categories => expenseCategories.contains(_category)
      ? expenseCategories
      : [...expenseCategories, _category];

  @override
  void dispose() {
    for (final c in [_title, _amount, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      Expense(
        id: widget.expense?.id,
        tripId: widget.tripId,
        title: _title.text.trim(),
        amount: parseAmount(_amount.text)!,
        category: _category,
        date: toStorageDate(_date),
        notes: _notes.text.trim(),
        paidBy: _paidBy,
        sharedWith: _paidBy == null
            ? const []
            : widget.people.map((p) => p.id!).where(_shared.contains).toList(),
      ),
    );
  }

  /// "Paid by" dropdown plus a chip for each person who shares the cost.
  List<Widget> _splitSection() {
    if (widget.people.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text(
            'Tip: add people with the "People" button to split expenses.',
            style: TextStyle(color: Colors.grey),
          ),
        ),
      ];
    }
    final amount = parseAmount(_amount.text);
    return [
      DropdownButtonFormField<int?>(
        initialValue: _paidBy,
        decoration: const InputDecoration(labelText: 'Paid by'),
        items: [
          const DropdownMenuItem(value: null, child: Text('Not split')),
          for (final p in widget.people)
            DropdownMenuItem(value: p.id, child: Text(p.name)),
        ],
        onChanged: (v) => setState(() => _paidBy = v),
      ),
      if (_paidBy != null)
        FormField<void>(
          validator: (_) => validateSplit(_paidBy, _shared),
          builder: (field) => InputDecorator(
            decoration: InputDecoration(
              labelText: 'Shared equally by',
              border: InputBorder.none,
              errorText: field.errorText,
              helperText: (amount != null && amount > 0 && _shared.isNotEmpty)
                  ? 'PKR ${formatMoney(equalShare(amount, _shared.length))} each'
                  : null,
            ),
            child: Wrap(
              spacing: 6,
              children: [
                for (final p in widget.people)
                  FilterChip(
                    label: Text(p.name),
                    selected: _shared.contains(p.id),
                    onSelected: (on) {
                      setState(
                        () => on ? _shared.add(p.id!) : _shared.remove(p.id),
                      );
                      field.didChange(null);
                      // Clear the "choose at least one" error as soon as
                      // it is fixed, instead of waiting for Save.
                      if (field.hasError) field.validate();
                    },
                  ),
              ],
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.expense == null ? 'Add expense' : 'Edit expense'),
    content: Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Title'),
              validator: (v) => validateRequired(v, 'a title'),
            ),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: 'PKR ',
              ),
              validator: validateExpenseAmount,
              onChanged: (_) => setState(() {}), // refresh "PKR X each"
            ),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final c in _categories)
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _category = v);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Date'),
              subtitle: Text(formatTripDate(toStorageDate(_date))),
              trailing: const Icon(Icons.calendar_today),
              onTap: _pickDate,
            ),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
            ),
            ..._splitSection(),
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
