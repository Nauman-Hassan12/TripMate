import 'package:flutter/material.dart';

import '../database/trip_database.dart';
import '../models/participant.dart';
import '../utils/trip_helpers.dart';

/// Lists the people sharing a trip's costs. Used later for splitting expenses.
class ParticipantsScreen extends StatefulWidget {
  final int tripId;
  final String tripName;

  const ParticipantsScreen({
    super.key,
    required this.tripId,
    required this.tripName,
  });

  @override
  State<ParticipantsScreen> createState() => _ParticipantsScreenState();
}

class _ParticipantsScreenState extends State<ParticipantsScreen> {
  final db = TripDatabase.instance;
  List<Participant> people = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await db.getParticipants(widget.tripId);
      if (!mounted) return;
      setState(() {
        people = result;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      showMessage('Could not load people: $e');
    }
  }

  void showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> openForm([Participant? existing]) async {
    final otherNames = people
        .where((p) => p.id != existing?.id)
        .map((p) => p.name)
        .toList();
    final name = await showDialog<String>(
      context: context,
      builder: (_) =>
          NameDialog(initialName: existing?.name, otherNames: otherNames),
    );
    if (name == null) return;
    try {
      final p = Participant(
        id: existing?.id,
        tripId: widget.tripId,
        name: name,
      );
      if (existing == null) {
        await db.addParticipant(p);
      } else {
        await db.updateParticipant(p);
      }
      await load();
    } catch (e) {
      if (!mounted) return;
      showMessage('Could not save person: $e');
    }
  }

  Future<void> confirmDelete(Participant p) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${p.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (yes != true || p.id == null) return;
    try {
      await db.deleteParticipant(p.id!);
      await load();
    } catch (e) {
      if (!mounted) return;
      showMessage('Could not remove person: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${widget.tripName} people')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => openForm(),
      icon: const Icon(Icons.person_add),
      label: const Text('Add person'),
    ),
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : people.isEmpty
        ? const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No people yet.\nAdd everyone who is sharing the costs '
                'of this trip, including yourself.',
                textAlign: TextAlign.center,
              ),
            ),
          )
        : ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            children: [
              for (final p in people)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Text(p.name.characters.first.toUpperCase()),
                    ),
                    title: Text(p.name),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) {
                        if (v == 'edit') openForm(p);
                        if (v == 'delete') confirmDelete(p);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Rename')),
                        PopupMenuItem(value: 'delete', child: Text('Remove')),
                      ],
                    ),
                  ),
                ),
            ],
          ),
  );
}

/// Asks for a person's name. Returns the trimmed name, or null if cancelled.
/// Rejects empty names and names already used on this trip.
class NameDialog extends StatefulWidget {
  final String? initialName;
  final List<String> otherNames;

  const NameDialog({super.key, this.initialName, this.otherNames = const []});

  @override
  State<NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<NameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialName ?? '');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String? _validate(String? value) {
    final empty = validateRequired(value, 'a name');
    if (empty != null) return empty;
    final lower = value!.trim().toLowerCase();
    if (widget.otherNames.any((n) => n.toLowerCase() == lower)) {
      return 'This name is already added';
    }
    return null;
  }

  void _save() {
    if (_formKey.currentState!.validate()) {
      Navigator.pop(context, _name.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.initialName == null ? 'Add person' : 'Rename person'),
    content: Form(
      key: _formKey,
      child: TextFormField(
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Name'),
        validator: _validate,
        onFieldSubmitted: (_) => _save(),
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
