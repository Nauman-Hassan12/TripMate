import 'package:flutter/material.dart';

import '../database/trip_database.dart';
import '../models/expense.dart';
import '../models/participant.dart';
import '../models/search_filters.dart';
import '../utils/trip_helpers.dart';
import '../widgets/feedback.dart';
import 'balances_screen.dart';
import 'expense_filter_sheet.dart';
import 'expense_form_dialog.dart';
import 'participants_screen.dart';
import '../widgets/animations.dart';
import '../widgets/search_field.dart';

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
  List<Participant> people = [];
  bool loading = true;
  String? loadError;

  /// Search text and filters. [matches] is null when nothing is filtered.
  ExpenseFilter filter = const ExpenseFilter();
  List<Expense>? matches;
  final searchText = TextEditingController();
  int _searchRun = 0;

  /// The expenses listed: all of them, or only the matching ones.
  /// The budget summary always uses all expenses.
  List<Expense> get shown => matches ?? expenses;

  double get totalSpent => expenses.fold(0, (sum, item) => sum + item.amount);

  @override
  void initState() {
    super.initState();
    loadExpenses();
  }

  @override
  void dispose() {
    searchText.dispose();
    super.dispose();
  }

  /// Runs the search in SQLite. Results of an older, slower search that
  /// finish after a newer one are ignored.
  Future<void> search() async {
    final run = ++_searchRun;
    if (filter.isEmpty) {
      setState(() => matches = null);
      return;
    }
    try {
      final result = await db.searchExpenses(widget.tripId, filter);
      if (!mounted || run != _searchRun) return;
      setState(() => matches = result);
    } catch (e) {
      if (mounted) showMessage(context, 'Could not search expenses: $e');
    }
  }

  void setFilter(ExpenseFilter f) {
    filter = f;
    search();
  }

  void clearSearch() {
    searchText.clear();
    setFilter(const ExpenseFilter());
  }

  Future<void> openFilters() async {
    final chosen = await showModalBottomSheet<ExpenseFilter>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ExpenseFilterSheet(initial: filter, people: people),
    );
    if (chosen != null) setFilter(chosen);
  }

  /// The chips for the filters in use, each with its own remove button.
  List<(String, VoidCallback)> activeFilterChips() {
    final f = filter;
    String money(double v) => 'PKR ${formatMoney(v)}';
    return [
      if (f.category case final c?) (c, () => setFilter(f.without('category'))),
      if (f.datePreset != DatePreset.all)
        (
          f.datePreset == DatePreset.custom
              ? '${formatTripDate(toStorageDate(f.from!))} – '
                    '${formatTripDate(toStorageDate(f.to!))}'
              : f.datePreset.label,
          () => setFilter(f.without('date')),
        ),
      if (f.minAmount case final v?)
        ('Min ${money(v)}', () => setFilter(f.without('min'))),
      if (f.maxAmount case final v?)
        ('Max ${money(v)}', () => setFilter(f.without('max'))),
      if (f.paidBy case final id?)
        ('Paid by ${personName(id)}', () => setFilter(f.without('paidBy'))),
      if (f.splitMethod case final m?)
        ('Split: ${m.label}', () => setFilter(f.without('split'))),
    ];
  }

  Widget searchBar() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
    child: Row(
      children: [
        Expanded(
          child: SearchField(
            controller: searchText,
            hint: 'Search title, notes, category or person',
            onSearch: (q) => setFilter(filter.withQuery(q)),
          ),
        ),
        IconButton(
          tooltip: 'Filters',
          onPressed: openFilters,
          icon: Badge(
            isLabelVisible: filter.activeFilters > 0,
            label: Text('${filter.activeFilters}'),
            child: const Icon(Icons.tune),
          ),
        ),
      ],
    ),
  );

  Future<void> loadExpenses() async {
    try {
      final result = await db.getExpenses(widget.tripId);
      final peopleResult = await db.getParticipants(widget.tripId);
      if (!mounted) return;
      setState(() {
        expenses = result;
        people = peopleResult;
        loading = false;
        loadError = null;
      });
      if (!filter.isEmpty) await search(); // keep the results up to date
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = 'Could not load expenses.\n$e';
      });
    }
  }

  Future<void> openForm([Expense? old]) async {
    final expense = await showDialog<Expense>(
      context: context,
      builder: (_) => ExpenseFormDialog(
        tripId: widget.tripId,
        expense: old,
        people: people,
      ),
    );
    if (expense == null) return;
    try {
      if (old == null) {
        await db.addExpense(expense);
      } else {
        await db.updateExpense(expense);
      }
      await loadExpenses();
      if (mounted) {
        showMessage(context, old == null ? 'Expense added' : 'Expense updated');
      }
    } catch (e) {
      if (mounted) showMessage(context, 'Could not save expense: $e');
    }
  }

  Future<void> deleteExpense(Expense expense) async {
    if (expense.id == null) return;
    final yes = await confirmDestructive(
      context,
      title: 'Delete "${expense.title}"?',
      message: '${money(expense.amount)} will be removed from this trip.',
    );
    if (!yes) return;
    try {
      await db.deleteExpense(expense.id!);
      await loadExpenses();
      if (mounted) showMessage(context, 'Expense deleted');
    } catch (e) {
      if (mounted) showMessage(context, 'Could not delete expense: $e');
    }
  }

  String money(double value) => 'PKR ${formatMoney(value)}';

  String personName(int id) => people
      .firstWhere(
        (p) => p.id == id,
        orElse: () => Participant(tripId: widget.tripId, name: 'Unknown'),
      )
      .name;

  /// e.g. "Paid by Ali · shared by 3", "Paid by Ali · for Sara",
  /// "Paid by Ali · custom amounts for 3" or "Paid by Ali · by % for 3".
  String splitText(Expense e) {
    final n = e.sharedWith.length;
    final shared = n == 1
        ? 'for ${personName(e.sharedWith.first)}'
        : switch (e.splitMethod) {
            SplitMethod.equal => 'shared by $n',
            SplitMethod.amount => 'custom amounts for $n',
            SplitMethod.percent => 'by percentage for $n',
          };
    return 'Paid by ${personName(e.paidBy!)} · $shared';
  }

  Future<void> openPeople() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ParticipantsScreen(
          tripId: widget.tripId,
          tripName: widget.tripName,
        ),
      ),
    );
    await loadExpenses(); // names may have changed
  }

  void openBalances() => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) =>
          BalancesScreen(tripId: widget.tripId, tripName: widget.tripName),
    ),
  );

  /// Shortcut to the balances screen, shown once the trip has people.
  Widget groupSplitCard() {
    final splitCount = expenses.where((e) => e.isSplit).length;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: ListTile(
        leading: const Icon(Icons.balance),
        title: const Text('Group split'),
        subtitle: Text(
          '${people.length} people · $splitCount split '
          'expense${splitCount == 1 ? '' : 's'}',
        ),
        trailing: const Text('Who owes whom ›'),
        onTap: openBalances,
      ),
    );
  }

  Widget summaryCard() {
    final budget = widget.tripBudget;
    final remaining = budget - totalSpent;
    final over = remaining < 0;
    final error = Theme.of(context).colorScheme.error;
    return Card(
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
            _summary('Trip budget', money(budget)),
            _summary('Total spent', money(totalSpent)),
            _summary(
              over ? 'Over budget by' : 'Remaining',
              money(remaining.abs()),
              color: over ? error : Colors.green.shade700,
            ),
            const SizedBox(height: 8),
            // A zero budget has no meaningful percentage: show the bar full
            // once anything is spent, instead of dividing by zero.
            AnimatedBar(
              value: budget <= 0
                  ? (totalSpent > 0 ? 1 : 0)
                  : (totalSpent / budget).clamp(0.0, 1.0),
              color: over ? error : null,
              minHeight: 6,
            ),
            if (over)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'You are over your trip budget.',
                  style: TextStyle(color: error),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget expenseCard(Expense item) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: ListTile(
      leading: const CircleAvatar(child: Icon(Icons.receipt_long)),
      // Title and amount share one row; the title shrinks/wraps for long
      // amounts instead of pushing the row off the screen.
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(item.title)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              money(item.amount),
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      subtitle: Text(
        [
          '${item.category} • ${formatTripDate(item.date)}',
          if (item.isSplit) splitText(item),
          if (item.notes.isNotEmpty) item.notes,
        ].join('\n'),
      ),
      trailing: PopupMenuButton<String>(
        tooltip: 'Expense options',
        onSelected: (value) {
          if (value == 'edit') openForm(item);
          if (value == 'delete') deleteExpense(item);
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Edit')),
          PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      ),
      onTap: () => openForm(item),
    ),
  );

  Widget body() {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: loadExpenses, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    // Cards that scroll above the list: summary and group split.
    final header = <Widget>[
      summaryCard(),
      if (people.isNotEmpty) groupSplitCard(),
    ];
    final Widget? emptyMessage = shown.isNotEmpty
        ? null
        : matches != null
        ? NoMatches(what: 'expenses', onClear: clearSearch)
        : const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('No expenses yet. Tap "Add expense".')),
          );
    // The search box and filter chips stay at the top while scrolling.
    return Column(
      children: [
        searchBar(),
        ActiveFilters(
          filters: activeFilterChips(),
          onClearAll: () => setFilter(filter.cleared()),
        ),
        // While searching, the result count is always in view.
        if (matches case final found?)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(
              found.isEmpty
                  ? 'No matching expenses found.'
                  : '${found.length} of ${expenses.length} expenses · '
                        'PKR ${formatMoney(found.fold(0.0, (s, e) => s + e.amount))}',
              style: const TextStyle(color: Colors.grey),
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 88),
            itemCount:
                header.length + (emptyMessage == null ? shown.length : 1),
            itemBuilder: (_, index) {
              if (index < header.length) return header[index];
              if (emptyMessage != null) return emptyMessage;
              final i = index - header.length;
              return FadeSlideIn(index: i, child: expenseCard(shown[i]));
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${widget.tripName} expenses'),
      actions: [
        TextButton.icon(
          onPressed: openPeople,
          icon: const Icon(Icons.group),
          label: const Text('People'),
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => openForm(),
      icon: const Icon(Icons.add),
      label: const Text('Add expense'),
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
        child: body(),
      ),
    ),
  );

  Widget _summary(String label, String value, {Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.w600, color: color),
        ),
      ],
    ),
  );
}
