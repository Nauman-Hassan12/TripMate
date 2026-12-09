import 'package:flutter/material.dart';

import '../database/trip_database.dart';
import '../models/packing_item.dart';
import '../widgets/feedback.dart' as feedback;
import 'packing_item_dialog.dart';
import '../widgets/animations.dart';

/// A trip's packing checklist: items grouped by category, ticked off as
/// they are packed, with an "X of Y packed" progress bar at the top.
class PackingScreen extends StatefulWidget {
  final int tripId;
  final String tripName;

  const PackingScreen({
    super.key,
    required this.tripId,
    required this.tripName,
  });

  @override
  State<PackingScreen> createState() => _PackingScreenState();
}

class _PackingScreenState extends State<PackingScreen> {
  final db = TripDatabase.instance;
  List<PackingItem> items = [];
  bool loading = true;
  String? loadError;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await db.getPackingItems(widget.tripId);
      if (!mounted) return;
      setState(() {
        items = result;
        loading = false;
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = 'Could not load the packing list.\n$e';
      });
    }
  }

  void showMessage(String text) => feedback.showMessage(context, text);

  Future<void> openForm([PackingItem? existing]) async {
    final otherNames = items
        .where((i) => i.id != existing?.id)
        .map((i) => i.name)
        .toList();
    final item = await showDialog<PackingItem>(
      context: context,
      builder: (_) => PackingItemDialog(
        tripId: widget.tripId,
        item: existing,
        otherNames: otherNames,
      ),
    );
    if (item == null) return;
    try {
      if (existing == null) {
        await db.addPackingItem(item);
      } else {
        await db.updatePackingItem(item);
      }
      await load();
    } catch (e) {
      if (!mounted) return;
      showMessage('Could not save item: $e');
    }
  }

  /// Saves the tick straight away and updates only that row on screen.
  Future<void> togglePacked(PackingItem item, bool packed) async {
    final updated = item.copyWith(packed: packed);
    try {
      await db.updatePackingItem(updated);
      if (!mounted) return;
      setState(() {
        items = [for (final i in items) i.id == item.id ? updated : i];
      });
    } catch (e) {
      if (!mounted) return;
      showMessage('Could not update item: $e');
    }
  }

  Future<void> confirmDelete(PackingItem item) async {
    if (item.id == null) return;
    final yes = await feedback.confirmDestructive(
      context,
      title: 'Remove "${item.name}"?',
      action: 'Remove',
    );
    if (!yes) return;
    try {
      await db.deletePackingItem(item.id!);
      await load();
    } catch (e) {
      if (!mounted) return;
      showMessage('Could not remove item: $e');
    }
  }

  /// Adds the common items that are not on the list yet.
  Future<void> addCommonItems() async {
    final existing = items.map((i) => i.name.toLowerCase()).toSet();
    final missing = [
      for (final (name, category) in commonPackingItems)
        if (!existing.contains(name.toLowerCase()))
          PackingItem(tripId: widget.tripId, name: name, category: category),
    ];
    if (missing.isEmpty) {
      showMessage('All common items are already on the list');
      return;
    }
    try {
      await db.addPackingItems(missing);
      await load();
      if (!mounted) return;
      showMessage(
        'Added ${missing.length} item${missing.length == 1 ? '' : 's'}',
      );
    } catch (e) {
      if (!mounted) return;
      showMessage('Could not add items: $e');
    }
  }

  Future<void> unpackAll() async {
    final yes = await feedback.confirmDestructive(
      context,
      title: 'Untick all items?',
      message: 'Useful for packing again for the trip home.',
      action: 'Untick all',
    );
    if (!yes) return;
    try {
      await db.unpackAll(widget.tripId);
      await load();
    } catch (e) {
      if (!mounted) return;
      showMessage('Could not untick items: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${widget.tripName} packing'),
      actions: [
        PopupMenuButton<String>(
          tooltip: 'Packing options',
          onSelected: (v) {
            if (v == 'common') addCommonItems();
            if (v == 'unpack') unpackAll();
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'common',
              child: Text('Add common items'),
            ),
            PopupMenuItem(
              value: 'unpack',
              enabled: items.any((i) => i.packed),
              child: const Text('Untick all'),
            ),
          ],
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: loadError == null ? () => openForm() : null,
      icon: const Icon(Icons.add),
      label: const Text('Add item'),
    ),
    body: smoothSwitch(
      KeyedSubtree(
        key: ValueKey(
          loading
              ? 'loading'
              : loadError != null
              ? 'error'
              : 'ready',
        ),
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : loadError != null
            ? errorView()
            : items.isEmpty
            ? emptyView()
            : listView(),
      ),
    ),
  );

  Widget listView() => ListView(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
    children: [
      progressCard(),
      for (final category in categoriesInUse()) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
          child: Text(category, style: Theme.of(context).textTheme.titleSmall),
        ),
        for (final (i, item)
            in items.where((i) => categoryOf(i) == category).indexed)
          FadeSlideIn(index: i, child: itemCard(item)),
      ],
    ],
  );

  /// Items with a category that is no longer listed are shown under "Other".
  String categoryOf(PackingItem i) =>
      packingCategories.contains(i.category) ? i.category : 'Other';

  List<String> categoriesInUse() => [
    for (final c in packingCategories)
      if (items.any((i) => categoryOf(i) == c)) c,
  ];

  Widget progressCard() {
    final packed = items.where((i) => i.packed).length;
    final done = packed == items.length;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              done ? 'All packed!' : '$packed of ${items.length} packed',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            AnimatedBar(
              value: packed / items.length,
              color: done ? Colors.green : scheme.primary,
            ),
          ],
        ),
      ),
    );
  }

  Widget itemCard(PackingItem item) => Card(
    child: Row(
      children: [
        Expanded(
          child: CheckboxListTile(
            value: item.packed,
            onChanged: (v) => togglePacked(item, v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            // Crossing out fades in smoothly when the item is ticked.
            title: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 250),
              style: DefaultTextStyle.of(context).style.copyWith(
                fontSize: 16,
                decoration: item.packed
                    ? TextDecoration.lineThrough
                    : TextDecoration.none,
                color: item.packed
                    ? Colors.grey
                    : Theme.of(context).colorScheme.onSurface,
              ),
              child: Text(item.name),
            ),
          ),
        ),
        PopupMenuButton<String>(
          tooltip: 'Item options',
          onSelected: (v) {
            if (v == 'edit') openForm(item);
            if (v == 'delete') confirmDelete(item);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'edit', child: Text('Edit')),
            PopupMenuItem(value: 'delete', child: Text('Remove')),
          ],
        ),
      ],
    ),
  );

  Widget emptyView() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.luggage_outlined, size: 64, color: Colors.grey),
          const SizedBox(height: 12),
          const Text(
            'Nothing on the packing list yet.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: addCommonItems,
            icon: const Icon(Icons.playlist_add),
            label: const Text('Add common items'),
          ),
        ],
      ),
    ),
  );

  Widget errorView() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.red),
          const SizedBox(height: 12),
          Text(loadError!, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              setState(() => loading = true);
              load();
            },
            child: const Text('Retry'),
          ),
        ],
      ),
    ),
  );
}
