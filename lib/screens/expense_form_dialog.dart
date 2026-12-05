import 'package:flutter/material.dart';

import '../models/expense.dart';
import '../utils/trip_helpers.dart';

/// Dialog for adding or editing an expense.
/// Returns the validated [Expense] when saved, or null when cancelled.
/// The caller saves it to the database.
class ExpenseFormDialog extends StatefulWidget {
  final int tripId;
  final Expense? expense;

  const ExpenseFormDialog({super.key, required this.tripId, this.expense});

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
      ),
    );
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
