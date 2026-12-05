import 'package:flutter/material.dart';

import '../database/trip_database.dart';
import '../models/expense.dart';
import '../utils/trip_helpers.dart';
import 'participants_screen.dart';

class ExpensesScreen extends StatefulWidget {
  final int tripId;
  final String tripName;
  final double tripBudget;

  const ExpensesScreen({
    super.key,
    required this.tripId,
    required this.tripName,
    required this.tripBudget,
  });

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  final db = TripDatabase.instance;
  List<Expense> expenses = [];
  bool loading = true;

  double get totalSpent => expenses.fold(0, (sum, item) => sum + item.amount);

  @override
  void initState() {
    super.initState();
    loadExpenses();
  }

  Future<void> loadExpenses() async {
    final result = await db.getExpenses(widget.tripId);
    if (!mounted) return;
    setState(() {
      expenses = result;
      loading = false;
    });
  }

  Future<void> showExpenseForm({Expense? expense}) async {
    final title = TextEditingController(text: expense?.title ?? '');
    final amount = TextEditingController(
      text: expense == null ? '' : _amountText(expense.amount),
    );
    final notes = TextEditingController(text: expense?.notes ?? '');
    final formKey = GlobalKey<FormState>();
    String category = expense?.category ?? 'Food';
    DateTime date =
        (expense == null ? null : parseStorageDate(expense.date)) ??
        DateTime.now();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(expense == null ? 'Add expense' : 'Edit expense'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: title,
                    decoration: const InputDecoration(labelText: 'Title'),
                    validator: (v) => validateRequired(v, 'a title'),
                  ),
                  TextFormField(
                    controller: amount,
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
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items:
                        [
                              'Food',
                              'Transport',
                              'Accommodation',
                              'Shopping',
                              'Activities',
                              'Other',
                            ]
                            .map(
                              (v) => DropdownMenuItem(value: v, child: Text(v)),
                            )
                            .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => category = v);
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Date'),
                    subtitle: Text(formatTripDate(toStorageDate(date))),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) setDialogState(() => date = picked);
                    },
                  ),
                  TextFormField(
                    controller: notes,
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final item = Expense(
                  id: expense?.id,
                  tripId: widget.tripId,
                  title: title.text.trim(),
                  amount: parseAmount(amount.text)!,
                  category: category,
                  date: toStorageDate(date),
                  notes: notes.text.trim(),
                );
                try {
                  if (expense == null) {
                    await db.addExpense(item);
                  } else {
                    await db.updateExpense(item);
                  }
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Could not save expense: $e')),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    title.dispose();
    amount.dispose();
    notes.dispose();
    if (saved == true) loadExpenses();
  }

  Future<void> deleteExpense(Expense expense) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete expense?'),
        content: Text('Delete "${expense.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true && expense.id != null) {
      await db.deleteExpense(expense.id!);
      loadExpenses();
    }
  }

  /// Same "PKR 25,000" style as the trip cards. Paisa are rounded for display
  /// only; the exact amount stays in the database.
  String money(double value) => 'PKR ${formatMoney(value)}';

  /// Shows 850.0 as "850" in the edit form, but keeps real decimals (850.5).
  String _amountText(double value) =>
      value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value';

  @override
  Widget build(BuildContext context) {
    final remaining = widget.tripBudget - totalSpent;
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.tripName} Expenses'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ParticipantsScreen(
                  tripId: widget.tripId,
                  tripName: widget.tripName,
                ),
              ),
            ),
            icon: const Icon(Icons.group),
            label: const Text('People'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showExpenseForm(),
        icon: const Icon(Icons.add),
        label: const Text('Add expense'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Card(
                  margin: const EdgeInsets.all(12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Trip budget summary',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 10),
                        _summary('Trip budget', money(widget.tripBudget)),
                        _summary('Total spent', money(totalSpent)),
                        _summary(
                          'Remaining',
                          money(remaining),
                          color: remaining < 0 ? Colors.red : Colors.green,
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: widget.tripBudget <= 0
                              ? 0
                              : (totalSpent / widget.tripBudget).clamp(
                                  0.0,
                                  1.0,
                                ),
                        ),
                        if (remaining < 0)
                          const Text(
                            'You are over your trip budget.',
                            style: TextStyle(color: Colors.red),
                          ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: expenses.isEmpty
                      ? const Center(
                          child: Text('No expenses yet. Tap Add expense.'),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 88),
                          itemCount: expenses.length,
                          itemBuilder: (context, index) {
                            final item = expenses[index];
                            return Card(
                              margin: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              child: ListTile(
                                title: Text(item.title),
                                subtitle: Text(
                                  '${item.category} • ${formatTripDate(item.date)}'
                                  '${item.notes.isEmpty ? '' : '\n${item.notes}'}',
                                ),
                                leading: const CircleAvatar(
                                  child: Icon(Icons.receipt_long),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      money(item.amount),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      onSelected: (value) {
                                        if (value == 'edit') {
                                          showExpenseForm(expense: item);
                                        }
                                        if (value == 'delete') {
                                          deleteExpense(item);
                                        }
                                      },
                                      itemBuilder: (context) => const [
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: Text('Edit'),
                                        ),
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: Text('Delete'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }

  Widget _summary(String label, String value, {Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.w600, color: color),
        ),
      ],
    ),
  );
}
