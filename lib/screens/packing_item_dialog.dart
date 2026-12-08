import 'package:flutter/material.dart';

import '../models/packing_item.dart';
import '../utils/trip_helpers.dart';

/// Adds or edits one packing item. Returns the item, or null if cancelled.
/// Rejects empty names and names already on this trip's list.
class PackingItemDialog extends StatefulWidget {
  final int tripId;
  final PackingItem? item;
  final List<String> otherNames;
  final String defaultCategory;

  const PackingItemDialog({
    super.key,
    required this.tripId,
    this.item,
    this.otherNames = const [],
    this.defaultCategory = 'Other',
  });

  @override
  State<PackingItemDialog> createState() => _PackingItemDialogState();
}

class _PackingItemDialogState extends State<PackingItemDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late String _category = _validCategory(
    widget.item?.category ?? widget.defaultCategory,
  );

  /// Falls back to "Other" if a stored category is no longer in the list.
  static String _validCategory(String c) =>
      packingCategories.contains(c) ? c : 'Other';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String? _validate(String? value) {
    final empty = validateRequired(value, 'an item');
    if (empty != null) return empty;
    final lower = value!.trim().toLowerCase();
    if (widget.otherNames.any((n) => n.toLowerCase() == lower)) {
      return 'This item is already on the list';
    }
    return null;
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final name = _name.text.trim();
    final existing = widget.item;
    Navigator.pop(
      context,
      existing == null
          ? PackingItem(tripId: widget.tripId, name: name, category: _category)
          : existing.copyWith(name: name, category: _category),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.item == null ? 'Add item' : 'Edit item'),
    content: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Item'),
            validator: _validate,
            onFieldSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Category'),
            items: [
              for (final c in packingCategories)
                DropdownMenuItem(value: c, child: Text(c)),
            ],
            onChanged: (v) => setState(() => _category = v ?? _category),
          ),
        ],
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
