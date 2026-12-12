import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../database/trip_database.dart';
import '../models/itinerary_item.dart';
import '../models/search_filters.dart';
import '../models/trip.dart';
import '../utils/itinerary_dates.dart';
import '../utils/trip_helpers.dart';
import '../widgets/animations.dart';
import '../widgets/feedback.dart';
import '../widgets/search_field.dart';
import 'activity_form_dialog.dart';

/// Key of the "All days" choice in the date strip.
const allDays = 'all';

/// Key of the "Not scheduled" group (activities without a date).
const notScheduled = '';

/// The trip's plan, day by day on the real calendar dates.
class ItineraryScreen extends StatefulWidget {
  final Trip trip;

  const ItineraryScreen({super.key, required this.trip});

  @override
  State<ItineraryScreen> createState() => _ItineraryScreenState();
}

class _ItineraryScreenState extends State<ItineraryScreen> {
  final db = TripDatabase.instance;
  List<ItineraryItem> items = [];
  bool loading = true;
  String? loadError;

  /// [allDays], a date "yyyy-MM-dd", or [notScheduled].
  String selected = allDays;

  /// An activity to show highlighted, e.g. one just opened from search.
  int? highlightId;

  /// Search mode: the box replaces the title; [results] is null until
  /// something is typed or filtered.
  bool searching = false;
  ActivityFilter filter = const ActivityFilter();
  List<ItineraryItem>? results;
  final searchText = TextEditingController();
  int _searchRun = 0;

  @override
  void dispose() {
    searchText.dispose();
    super.dispose();
  }

  Future<void> search() async {
    final run = ++_searchRun;
    if (filter.isEmpty) {
      setState(() => results = null);
      return;
    }
    try {
      final found = await db.searchActivities(trip.id!, filter);
      if (!mounted || run != _searchRun) return;
      setState(() => results = found);
    } catch (e) {
      if (mounted) showMessage(context, 'Could not search activities: $e');
    }
  }

  void setFilter(ActivityFilter f) {
    filter = f;
    search();
  }

  void closeSearch() => setState(() {
    searching = false;
    searchText.clear();
    filter = const ActivityFilter();
    results = null;
  });

  Future<void> pickSearchDates() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: dates.isEmpty ? DateTime(2000) : dates.first,
      lastDate: dates.isEmpty ? DateTime(2100) : dates.last,
      initialDateRange: filter.hasDates
          ? DateTimeRange(start: filter.from!, end: filter.to!)
          : null,
    );
    if (picked != null) {
      setFilter(filter.copyWith(from: picked.start, to: picked.end));
    }
  }

  /// Opening a result shows its day with the activity highlighted.
  void openResult(ItineraryItem i) {
    closeSearch();
    showActivity(i);
  }

  Widget searchBody() {
    String day(DateTime d) => formatTripDate(toStorageDate(d));
    final chips = SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: filter.hasDates
                ? InputChip(
                    avatar: const Icon(Icons.date_range, size: 18),
                    label: Text('${day(filter.from!)} – ${day(filter.to!)}'),
                    onPressed: pickSearchDates,
                    onDeleted: () =>
                        setFilter(filter.copyWith(clearDates: true)),
                    deleteButtonTooltipMessage: 'Remove date filter',
                  )
                : ActionChip(
                    avatar: const Icon(Icons.date_range, size: 18),
                    label: const Text('Dates'),
                    onPressed: pickSearchDates,
                  ),
          ),
          for (final t in TimeFilter.values)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(t.label),
                selected: filter.time == t,
                onSelected: (_) => setFilter(filter.copyWith(time: t)),
              ),
            ),
        ],
      ),
    );
    final found = results;
    return Column(
      children: [
        chips,
        const Divider(height: 1),
        Expanded(
          child: found == null
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Search by activity, location or notes, or pick dates.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : found.isEmpty
              ? SingleChildScrollView(
                  child: NoMatches(
                    what: 'activities',
                    onClear: () {
                      searchText.clear();
                      setFilter(const ActivityFilter());
                    },
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  children: [
                    for (final i in found)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.event_note),
                          title: Text(i.title),
                          subtitle: Text(
                            [
                              [
                                i.isScheduled
                                    ? formatTripDate(i.date)
                                    : 'Not scheduled',
                                if (dayLabelFor(i.date, trip) case final d
                                    when d.isNotEmpty)
                                  d,
                                if (activityTimeRange(i) case final t
                                    when t.isNotEmpty)
                                  t,
                              ].join(' · '),
                              if (i.location.isNotEmpty) 'At ${i.location}',
                            ].join('\n'),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => openResult(i),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Trip get trip => widget.trip;
  late final dates = tripDates(trip.startDate, trip.endDate);

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await db.getItems(trip.id!);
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
        loadError = 'Could not load activities.\n$e';
      });
    }
  }

  /// Every group to show, in order: each trip date (even empty ones), any
  /// other dates that have activities, then "Not scheduled" if needed.
  List<String> get groups {
    final keys = {
      for (final d in dates) toStorageDate(d),
      for (final i in items)
        if (i.isScheduled) i.date,
    }.toList()..sort();
    if (items.any((i) => !i.isScheduled)) keys.add(notScheduled);
    return keys;
  }

  List<ItineraryItem> itemsOn(String key) => [
    for (final i in items)
      if (i.date == key) i,
  ];

  /// The date a new activity starts on: the selected day, else today if
  /// the trip is happening, else the first day.
  DateTime? suggestedDate() {
    if (selected != allDays && selected != notScheduled) {
      return parseStorageDate(selected);
    }
    final today = DateTime.now();
    for (final d in dates) {
      if (DateUtils.isSameDay(d, today)) return d;
    }
    return dates.isEmpty ? null : dates.first;
  }

  Future<void> openForm([ItineraryItem? old]) async {
    final item = await showDialog<ItineraryItem>(
      context: context,
      builder: (_) => ActivityFormDialog(
        trip: trip,
        item: old,
        initialDate: suggestedDate(),
      ),
    );
    if (item == null) return;
    try {
      if (old == null) {
        await db.addItem(item);
      } else {
        await db.updateItem(item);
      }
      await load();
      if (!mounted) return;
      // When one day is being viewed, follow the activity to its date.
      if (selected != allDays) setState(() => selected = item.date);
      showMessage(context, old == null ? 'Activity added' : 'Activity updated');
    } catch (e) {
      if (mounted) showMessage(context, 'Could not save activity: $e');
    }
  }

  Future<void> remove(ItineraryItem i) async {
    if (i.id == null) return;
    final yes = await confirmDestructive(
      context,
      title: 'Delete "${i.title}"?',
    );
    if (!yes) return;
    try {
      await db.deleteItem(i.id!);
      await load();
      if (mounted) showMessage(context, 'Activity deleted');
    } catch (e) {
      if (mounted) showMessage(context, 'Could not delete activity: $e');
    }
  }

  /// Shows one day and highlights an activity on it.
  void showActivity(ItineraryItem i) => setState(() {
    selected = i.date;
    highlightId = i.id;
  });

  // ---------------------------------------------------------------- strip

  Widget dayChip(String key, String top, String middle, String bottom) {
    final scheme = Theme.of(context).colorScheme;
    final isSelected = selected == key;
    final hasItems = key != allDays && itemsOn(key).isNotEmpty;
    final fg = isSelected ? scheme.onPrimary : scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Semantics(
        button: true,
        selected: isSelected,
        label: '$top $middle $bottom',
        excludeSemantics: true,
        child: InkWell(
          key: ValueKey('day-$key'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() {
            selected = key;
            highlightId = null;
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 60,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: isSelected ? scheme.primary : scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(top, style: TextStyle(fontSize: 11, color: fg)),
                Text(
                  middle,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: fg,
                  ),
                ),
                Text(bottom, style: TextStyle(fontSize: 11, color: fg)),
                const SizedBox(height: 3),
                // A dot marks days that already have plans.
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: hasItems
                        ? (isSelected ? scheme.onPrimary : scheme.primary)
                        : Colors.transparent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget dateStrip() {
    final unscheduled = itemsOn(notScheduled).length;
    return SizedBox(
      height: 88,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        children: [
          dayChip(allDays, 'All', '${items.length}', 'plans'),
          for (final key in groups)
            if (key != notScheduled)
              dayChip(
                key,
                DateFormat('EEE').format(parseStorageDate(key)!),
                DateFormat('d').format(parseStorageDate(key)!),
                switch (dayNumber(key, trip.startDate, trip.endDate)) {
                  final n? => 'Day $n',
                  null => DateFormat('MMM').format(parseStorageDate(key)!),
                },
              ),
          if (unscheduled > 0)
            dayChip(notScheduled, 'Not', '$unscheduled', 'dated'),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- list

  Widget dayHeader(String key) {
    final date = parseStorageDate(key);
    final day = dayNumber(key, trip.startDate, trip.endDate);
    final text = date == null
        ? 'Not scheduled'
        : '${formatDayHeading(date)}${day == null ? '' : ' – Day $day'}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
      child: Text(
        text,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }

  Widget emptyDay() => const Padding(
    padding: EdgeInsets.fromLTRB(4, 2, 4, 6),
    child: Text(
      'Nothing planned for this day yet.',
      style: TextStyle(color: Colors.grey),
    ),
  );

  Widget itemCard(ItineraryItem i) {
    final scheme = Theme.of(context).colorScheme;
    final when = activityTimeRange(i);
    final day = i.isScheduled ? dayLabelFor(i.date, trip) : '';
    return Card(
      key: ValueKey('activity-${i.id}'),
      color: i.id == highlightId ? scheme.primaryContainer : null,
      child: ListTile(
        leading: const Icon(Icons.event_note),
        title: Text(i.title),
        subtitle: Text(
          [
            [if (when.isNotEmpty) when, if (day.isNotEmpty) day].join(' · '),
            if (i.location.isNotEmpty) 'At ${i.location}',
            if (i.notes.isNotEmpty) i.notes,
            // An older activity whose day could not be matched to a date.
            if (!i.isScheduled && i.day.isNotEmpty) 'Was "${i.day}"',
          ].where((line) => line.isNotEmpty).join('\n'),
        ),
        trailing: PopupMenuButton<String>(
          tooltip: 'Activity options',
          onSelected: (v) {
            if (v == 'edit') openForm(i);
            if (v == 'delete') remove(i);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'edit', child: Text('Edit')),
            PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
        onTap: () => openForm(i),
      ),
    );
  }

  List<Widget> sections() {
    final keys = selected == allDays ? groups : [selected];
    return [
      for (final key in keys) ...[
        dayHeader(key),
        if (itemsOn(key).isEmpty) emptyDay(),
        for (final i in itemsOn(key)) itemCard(i),
      ],
    ];
  }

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
              FilledButton(onPressed: load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    if (items.isEmpty && dates.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No activities yet.\nTap "Activity" to plan your first one.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return Column(
      children: [
        dateStrip(),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
            children: [
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
                  child: Text(
                    'No activities yet. Pick a day above, then tap '
                    '"Activity" to plan it.',
                  ),
                ),
              for (final (n, w) in sections().indexed)
                FadeSlideIn(index: n, child: w),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => searching
      ? PopScope(
          canPop: false, // back closes the search first
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) closeSearch();
          },
          child: Scaffold(
            appBar: AppBar(
              leading: IconButton(
                tooltip: 'Close search',
                icon: const Icon(Icons.arrow_back),
                onPressed: closeSearch,
              ),
              titleSpacing: 0,
              title: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: SearchField(
                  controller: searchText,
                  autofocus: true,
                  hint: 'Search activities',
                  onSearch: (q) => setFilter(filter.copyWith(query: q)),
                ),
              ),
            ),
            body: searchBody(),
          ),
        )
      : Scaffold(
          appBar: AppBar(
            title: Text('${trip.name} itinerary'),
            actions: [
              IconButton(
                tooltip: 'Search activities',
                icon: const Icon(Icons.search),
                onPressed: loading || loadError != null
                    ? null
                    : () => setState(() => searching = true),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(20),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Text(
                  dates.isEmpty
                      ? trip.destination
                      : '${trip.destination} · ${formatTripDate(trip.startDate)} – '
                            '${formatTripDate(trip.endDate)}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => openForm(),
            icon: const Icon(Icons.add),
            label: const Text('Activity'),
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
}
