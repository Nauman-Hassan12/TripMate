import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../database/trip_database.dart';
import '../models/booking.dart';
import '../models/search_filters.dart';
import '../models/trip.dart';
import '../utils/trip_helpers.dart';
import '../widgets/feedback.dart' as feedback;
import 'booking_form_dialog.dart';
import '../widgets/animations.dart';
import '../widgets/search_field.dart';

/// Icon shown for each booking type.
IconData bookingIcon(String type) => switch (type) {
  'Hotel' => Icons.hotel,
  'Bus' => Icons.directions_bus,
  'Flight' => Icons.flight,
  'Train' => Icons.train,
  'Car' => Icons.directions_car,
  _ => Icons.confirmation_number_outlined,
};

/// When a booking is, e.g. "10 Dec 2026 · 2:30 PM", or "" if not set.
String bookingWhen(Booking b) => [
  if (b.date.isNotEmpty) formatTripDate(b.date),
  if (b.time.isNotEmpty) formatActivityTime(b.time),
].join(' · ');

/// A trip's hotel, transport and other bookings, in date order.
class BookingsScreen extends StatefulWidget {
  final Trip trip;

  const BookingsScreen({super.key, required this.trip});

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  final db = TripDatabase.instance;
  List<Booking> bookings = [];
  bool loading = true;
  String? loadError;

  /// Search text, types and dates. [matches] is null when not filtering.
  BookingFilter filter = const BookingFilter();
  List<Booking>? matches;
  final searchText = TextEditingController();
  int _searchRun = 0;

  List<Booking> get shown => matches ?? bookings;

  int get tripId => widget.trip.id!;

  @override
  void dispose() {
    searchText.dispose();
    super.dispose();
  }

  Future<void> search() async {
    final run = ++_searchRun;
    if (filter.isEmpty) {
      setState(() => matches = null);
      return;
    }
    try {
      final result = await db.searchBookings(tripId, filter);
      if (!mounted || run != _searchRun) return;
      setState(() => matches = result);
    } catch (e) {
      if (mounted) showMessage('Could not search bookings: $e');
    }
  }

  void setFilter(BookingFilter f) {
    filter = f;
    search();
  }

  void clearSearch() {
    searchText.clear();
    setFilter(const BookingFilter());
  }

  Future<void> pickDates() async {
    final start = parseStorageDate(widget.trip.startDate);
    final end = parseStorageDate(widget.trip.endDate);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: filter.hasDates
          ? DateTimeRange(start: filter.from!, end: filter.to!)
          : start != null && end != null && !end.isBefore(start)
          ? DateTimeRange(start: start, end: end)
          : null,
    );
    if (picked != null) {
      setFilter(filter.copyWith(from: picked.start, to: picked.end));
    }
  }

  /// Search box, a chip per booking type and a date filter.
  Widget searchArea() {
    String day(DateTime d) => formatTripDate(toStorageDate(d));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: SearchField(
            controller: searchText,
            hint: 'Search title, reference, notes or type',
            onSearch: (q) => setFilter(filter.copyWith(query: q)),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: filter.hasDates
                    ? InputChip(
                        avatar: const Icon(Icons.date_range, size: 18),
                        label: Text(
                          '${day(filter.from!)} – ${day(filter.to!)}',
                        ),
                        onPressed: pickDates,
                        onDeleted: () =>
                            setFilter(filter.copyWith(clearDates: true)),
                        deleteButtonTooltipMessage: 'Remove date filter',
                      )
                    : ActionChip(
                        avatar: const Icon(Icons.date_range, size: 18),
                        label: const Text('Dates'),
                        onPressed: pickDates,
                      ),
              ),
              for (final type in bookingTypes)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: Text(type),
                    selected: filter.types.contains(type),
                    onSelected: (on) => setFilter(
                      filter.copyWith(
                        types: on
                            ? {...filter.types, type}
                            : ({...filter.types}..remove(type)),
                      ),
                    ),
                  ),
                ),
              if (!filter.isEmpty)
                TextButton(
                  onPressed: clearSearch,
                  child: const Text('Clear filters'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await db.getBookings(tripId);
      if (!mounted) return;
      setState(() {
        bookings = result;
        loading = false;
        loadError = null;
      });
      if (!filter.isEmpty) await search();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = 'Could not load bookings.\n$e';
      });
    }
  }

  void showMessage(String text) => feedback.showMessage(context, text);

  Future<void> openForm([Booking? existing]) async {
    final booking = await showDialog<Booking>(
      context: context,
      builder: (_) => BookingFormDialog(
        tripId: tripId,
        booking: existing,
        suggestedDate: parseStorageDate(widget.trip.startDate),
      ),
    );
    if (booking == null) return;
    try {
      if (existing == null) {
        await db.addBooking(booking);
      } else {
        await db.updateBooking(booking);
      }
      await load();
      if (!mounted) return;
      showMessage(existing == null ? 'Booking added' : 'Booking updated');
    } catch (e) {
      if (!mounted) return;
      showMessage('Could not save booking: $e');
    }
  }

  Future<void> confirmDelete(Booking b) async {
    if (b.id == null) return;
    final yes = await feedback.confirmDestructive(
      context,
      title: 'Delete "${b.title}"?',
    );
    if (!yes) return;
    try {
      await db.deleteBooking(b.id!);
      await load();
      if (!mounted) return;
      showMessage('Booking deleted');
    } catch (e) {
      if (!mounted) return;
      showMessage('Could not delete booking: $e');
    }
  }

  Future<void> copyReference(Booking b) async {
    await Clipboard.setData(ClipboardData(text: b.reference));
    if (!mounted) return;
    showMessage('Reference copied');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${widget.trip.name} bookings')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: loadError == null ? () => openForm() : null,
      icon: const Icon(Icons.add),
      label: const Text('Add booking'),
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
            : bookings.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No bookings yet.\nSave hotel, bus, flight and other '
                    'booking details here so they are easy to find offline.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : Column(
                children: [
                  searchArea(),
                  Expanded(
                    child: shown.isEmpty
                        ? SingleChildScrollView(
                            child: NoMatches(
                              what: 'bookings',
                              onClear: clearSearch,
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
                            children: [
                              for (final (i, b) in shown.indexed)
                                FadeSlideIn(index: i, child: bookingCard(b)),
                            ],
                          ),
                  ),
                ],
              ),
      ),
    ),
  );

  Widget bookingCard(Booking b) {
    final when = bookingWhen(b);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8, right: 12),
              child: Icon(bookingIcon(b.type)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),
                  Text(b.title, style: Theme.of(context).textTheme.titleMedium),
                  Text(
                    when.isEmpty ? b.type : '${b.type} · $when',
                    style: const TextStyle(color: Colors.grey),
                  ),
                  if (b.reference.isNotEmpty)
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Ref: ${b.reference}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copy reference',
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          icon: const Icon(Icons.copy),
                          onPressed: () => copyReference(b),
                        ),
                      ],
                    ),
                  if (b.notes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(b.notes),
                    ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Booking options',
              onSelected: (v) {
                if (v == 'edit') openForm(b);
                if (v == 'delete') confirmDelete(b);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }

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
