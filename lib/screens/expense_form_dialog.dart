import 'package:flutter/material.dart';

import '../models/expense.dart';
import '../models/participant.dart';
import '../utils/settlement.dart';
import '../utils/split_input.dart';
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

  /// Equal, custom amount or percentage.
  late SplitMethod _method = (widget.expense?.isSplit ?? false)
      ? widget.expense!.splitMethod
      : SplitMethod.equal;

  /// One box per person for custom amounts (PKR) and for percentages,
  /// filled with the saved values when editing.
  late final Map<int, TextEditingController> _amountBoxes = {
    for (final p in widget.people)
      p.id!: TextEditingController(
        text: switch (widget.expense?.shareAmounts[p.id]) {
          final paisa? when widget.expense!.splitMethod == SplitMethod.amount =>
            amountInputText(toRupees(paisa)),
          _ => '',
        },
      ),
  };
  late final Map<int, TextEditingController> _percentBoxes = {
    for (final p in widget.people)
      p.id!: TextEditingController(
        text: switch (widget.expense?.sharePercents[p.id]) {
          final pc? => percentText(toBasisPoints(pc)),
          _ => '',
        },
      ),
  };

  /// The ticked people, in the order they were added to the trip.
  List<int> get _sharerIds =>
      widget.people.map((p) => p.id!).where(_shared.contains).toList();

  int get _totalPaisa => toPaisa(parseAmount(_amount.text) ?? 0);

  Iterable<String> _typed(Map<int, TextEditingController> boxes) =>
      _sharerIds.map((id) => boxes[id]!.text);

  /// Switching method: empty boxes start from an equal split, so the user
  /// only adjusts what is different.
  void _chooseMethod(SplitMethod m) {
    final ids = _sharerIds;
    if (m == SplitMethod.amount &&
        _totalPaisa > 0 &&
        ids.every((id) => _amountBoxes[id]!.text.trim().isEmpty)) {
      equalAmountTexts(
        _totalPaisa,
        ids,
      ).forEach((id, t) => _amountBoxes[id]!.text = t);
    }
    if (m == SplitMethod.percent &&
        ids.every((id) => _percentBoxes[id]!.text.trim().isEmpty)) {
      equalPercentTexts(ids).forEach((id, t) => _percentBoxes[id]!.text = t);
    }
    setState(() => _method = m);
  }

  /// An older expense may use a category that is not in the current list;
  /// keep it selectable so the dropdown does not crash.
  List<String> get _categories => expenseCategories.contains(_category)
      ? expenseCategories
      : [...expenseCategories, _category];

  @override
  void dispose() {
    for (final c in [
      _title,
      _amount,
      _notes,
      ..._amountBoxes.values,
      ..._percentBoxes.values,
    ]) {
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
    final split = _paidBy != null;
    final ids = split ? _sharerIds : const <int>[];
    final method = split ? _method : SplitMethod.equal;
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
        sharedWith: ids,
        splitMethod: method,
        shareAmounts: method == SplitMethod.amount
            ? {
                for (final id in ids)
                  id: parseShareAmount(_amountBoxes[id]!.text)!,
              }
            : const {},
        sharePercents: method == SplitMethod.percent
            ? {
                for (final id in ids)
                  id: parsePercent(_percentBoxes[id]!.text)! / 100,
              }
            : const {},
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
        // Fill the dialog's width; long names end with "…" instead of
        // pushing the field off a small screen.
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Paid by'),
        items: [
          const DropdownMenuItem(value: null, child: Text('Not split')),
          for (final p in widget.people)
            DropdownMenuItem(
              value: p.id,
              child: Text(p.name, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) => setState(() => _paidBy = v),
      ),
      if (_paidBy != null) ...[
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Split method',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<SplitMethod>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: SplitMethod.equal, label: Text('Equal')),
              ButtonSegment(value: SplitMethod.amount, label: Text('Amount')),
              ButtonSegment(value: SplitMethod.percent, label: Text('%')),
            ],
            selected: {_method},
            onSelectionChanged: (s) => _chooseMethod(s.first),
          ),
        ),
        FormField<void>(
          validator: (_) =>
              validateSplit(_paidBy, _shared) ??
              validateAllocation(
                _method,
                _totalPaisa,
                _typed(
                  _method == SplitMethod.percent ? _percentBoxes : _amountBoxes,
                ),
              ),
          builder: (field) => InputDecorator(
            decoration: InputDecoration(
              labelText: _method == SplitMethod.equal
                  ? 'Shared equally by'
                  : 'Shared by',
              border: InputBorder.none,
              errorText: field.errorText,
              errorMaxLines: 2,
              helperText: _helperText(amount),
              helperMaxLines: 2,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  children: [
                    for (final p in widget.people)
                      FilterChip(
                        label: Text(p.name),
                        selected: _shared.contains(p.id),
                        onSelected: (on) {
                          setState(
                            () =>
                                on ? _shared.add(p.id!) : _shared.remove(p.id),
                          );
                          field.didChange(null);
                          // Clear the error as soon as it is fixed,
                          // instead of waiting for Save.
                          if (field.hasError) field.validate();
                        },
                      ),
                  ],
                ),
                if (_method != SplitMethod.equal)
                  for (final p in widget.people)
                    if (_shared.contains(p.id)) _shareBox(p, field),
              ],
            ),
          ),
        ),
      ],
    ];
  }

  /// The live line under the people: "PKR 1,000 each",
  /// "PKR 500 remaining to allocate." or "Total allocated: 80%".
  String? _helperText(double? amount) {
    if (_shared.isEmpty) return null;
    switch (_method) {
      case SplitMethod.equal:
        return (amount != null && amount > 0)
            ? 'PKR ${formatMoney(equalShare(amount, _shared.length))} each'
            : null;
      case SplitMethod.amount:
        return amountAllocationStatus(_totalPaisa, _typed(_amountBoxes));
      case SplitMethod.percent:
        return percentAllocationStatus(_typed(_percentBoxes));
    }
  }

  /// One person's amount or percentage box. For a percentage it also shows
  /// what that comes to in rupees.
  Widget _shareBox(Participant p, FormFieldState<void> field) {
    final percent = _method == SplitMethod.percent;
    final box = (percent ? _percentBoxes : _amountBoxes)[p.id]!;
    String? worth;
    final bp = percent ? parsePercent(box.text) : null;
    if (bp != null) {
      final ids = _sharerIds;
      final percents = {
        for (final id in ids)
          id: (parsePercent(_percentBoxes[id]!.text) ?? 0) / 100,
      };
      // Show the exact paisa split once the total is 100%.
      final parts =
          ids.fold<int>(0, (s, id) => s + toBasisPoints(percents[id]!)) == 10000
          ? percentShares(_totalPaisa, ids, percents)
          : {p.id!: _totalPaisa * bp ~/ 10000};
      worth = '= ${paisaText(parts[p.id]!)}';
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: TextFormField(
        key: ValueKey('share-${p.id}'),
        controller: box,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: p.name,
          prefixText: percent ? null : 'PKR ',
          suffixText: percent ? '%' : null,
          helperText: worth,
          isDense: true,
        ),
        validator: percent ? validatePercent : validateShareAmount,
        onChanged: (_) {
          setState(() {});
          if (field.hasError) field.validate();
        },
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
              onChanged: (_) => setState(() {}), // refresh "PKR X each"
            ),
            DropdownButtonFormField<String>(
              initialValue: _category,
              isExpanded: true,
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
