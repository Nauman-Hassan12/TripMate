import 'package:flutter/material.dart';

import '../database/trip_database.dart';
import '../models/expense.dart';
import '../models/participant.dart';
import '../utils/settlement.dart';
import '../utils/trip_helpers.dart';
import '../widgets/animations.dart';

/// Shows what each person paid and owes for a trip, and who should pay whom
/// to settle up. Read-only: it is calculated from the split expenses.
class BalancesScreen extends StatefulWidget {
  final int tripId;
  final String tripName;

  const BalancesScreen({
    super.key,
    required this.tripId,
    required this.tripName,
  });

  @override
  State<BalancesScreen> createState() => _BalancesScreenState();
}

class _BalancesScreenState extends State<BalancesScreen> {
  List<Participant> people = [];
  List<Expense> expenses = [];
  bool loading = true;
  String? loadError;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final db = TripDatabase.instance;
      final p = await db.getParticipants(widget.tripId);
      final e = await db.getExpenses(widget.tripId);
      if (!mounted) return;
      setState(() {
        people = p;
        expenses = e;
        loading = false;
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = 'Could not load balances.\n$e';
      });
    }
  }

  String money(int paisa) => 'PKR ${formatMoney(toRupees(paisa))}';

  Widget sectionTitle(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
    child: Text(
      text,
      style: TextStyle(
        fontWeight: FontWeight.bold,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );

  Widget balanceCard(PersonBalance b) {
    final String status;
    final Color color;
    if (b.net > 0) {
      status = 'Gets back ${money(b.net)}';
      color = Colors.green.shade700;
    } else if (b.net < 0) {
      status = 'Owes ${money(-b.net)}';
      color = Theme.of(context).colorScheme.error;
    } else {
      status = 'Settled';
      color = Colors.grey.shade700;
    }
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          child: Text(b.person.name.characters.first.toUpperCase()),
        ),
        title: Text(b.person.name),
        subtitle: Text('Paid ${money(b.paid)} · Share ${money(b.share)}'),
        trailing: Text(
          status,
          textAlign: TextAlign.end,
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
      ),
    );
  }

  Widget transferCard(Transfer t) => Card(
    child: ListTile(
      leading: const Icon(Icons.payments_outlined),
      title: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: t.from.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const TextSpan(text: ' pays '),
            TextSpan(
              text: t.to.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
      trailing: Text(
        money(t.amount),
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
    ),
  );

  Widget message(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );

  Widget body() {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (loadError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            message(loadError!),
            FilledButton(onPressed: load, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (people.isEmpty) {
      return message(
        'No people on this trip yet.\n'
        'Add people from the Expenses screen, then choose "Paid by" '
        'on an expense to split it.',
      );
    }

    final split = expenses.where((e) => e.isSplit).toList();
    final unsplit = expenses.length - split.length;
    final balances = computeBalances(people, split);
    final transfers = settleUp(balances);
    final groupTotal = split.fold<int>(0, (sum, e) => sum + toPaisa(e.amount));

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Group spending: ${money(groupTotal)}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${split.length} split expense${split.length == 1 ? '' : 's'}'
                  '${unsplit > 0 ? ' · $unsplit not split (not included)' : ''}',
                ),
              ],
            ),
          ),
        ),
        sectionTitle('Settle up'),
        if (split.isEmpty)
          const Card(
            child: ListTile(
              title: Text('No split expenses yet'),
              subtitle: Text('Choose "Paid by" on an expense to split it.'),
            ),
          )
        else if (transfers.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.check_circle, color: Colors.green),
              title: Text('Everyone is settled up'),
            ),
          )
        else
          for (final (i, t) in transfers.indexed)
            FadeSlideIn(index: i, child: transferCard(t)),
        sectionTitle('Each person'),
        for (final (i, b) in balances.indexed)
          FadeSlideIn(index: i, child: balanceCard(b)),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
          child: Text(
            "Share = each person's part of the split expenses: equal, a "
            'custom amount or a percentage. Net = paid − share.',
            style: TextStyle(color: Colors.grey),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${widget.tripName} balances')),
    body: body(),
  );
}
