import '../utils/trip_helpers.dart';
import 'expense.dart';

/// Search text and filters for the Expenses, Bookings and Itinerary
/// screens. The database turns them into parameterised SQL; these classes
/// only hold the choices.

/// Quick date choices for expenses.
enum DatePreset {
  all('All dates'),
  today('Today'),
  thisWeek('This week'),
  thisMonth('This month'),
  custom('Custom range');

  final String label;
  const DatePreset(this.label);
}

/// A from–to range of "yyyy-MM-dd" dates, both included.
typedef DateRangeText = ({String from, String to});

DateRangeText rangeOf(DateTime from, DateTime to) =>
    (from: toStorageDate(from), to: toStorageDate(to));

/// The dates a preset covers on [today]. Weeks run Monday to Sunday.
DateRangeText? presetRange(
  DatePreset preset,
  DateTime today, {
  DateTime? from,
  DateTime? to,
}) {
  final day = DateTime(today.year, today.month, today.day);
  switch (preset) {
    case DatePreset.all:
      return null;
    case DatePreset.today:
      return rangeOf(day, day);
    case DatePreset.thisWeek:
      final monday = day.subtract(Duration(days: day.weekday - 1));
      return rangeOf(
        monday,
        DateTime(monday.year, monday.month, monday.day + 6),
      );
    case DatePreset.thisMonth:
      return rangeOf(
        DateTime(day.year, day.month, 1),
        DateTime(day.year, day.month + 1, 0), // last day of the month
      );
    case DatePreset.custom:
      return from == null || to == null ? null : rangeOf(from, to);
  }
}

class ExpenseFilter {
  /// Matches title, notes, category, payer or sharer name.
  final String query;
  final String? category;
  final DatePreset datePreset;

  /// Used when [datePreset] is [DatePreset.custom].
  final DateTime? from, to;
  final double? minAmount, maxAmount;
  final int? paidBy;
  final SplitMethod? splitMethod;

  const ExpenseFilter({
    this.query = '',
    this.category,
    this.datePreset = DatePreset.all,
    this.from,
    this.to,
    this.minAmount,
    this.maxAmount,
    this.paidBy,
    this.splitMethod,
  });

  /// Number of filters in use, not counting the search text.
  int get activeFilters => [
    category != null,
    datePreset != DatePreset.all,
    minAmount != null,
    maxAmount != null,
    paidBy != null,
    splitMethod != null,
  ].where((on) => on).length;

  bool get isEmpty => query.trim().isEmpty && activeFilters == 0;

  ExpenseFilter withQuery(String q) => ExpenseFilter(
    query: q,
    category: category,
    datePreset: datePreset,
    from: from,
    to: to,
    minAmount: minAmount,
    maxAmount: maxAmount,
    paidBy: paidBy,
    splitMethod: splitMethod,
  );

  /// Same search text with every filter cleared.
  ExpenseFilter cleared() => ExpenseFilter(query: query);

  /// A copy without one filter, for the "x" on an active-filter chip.
  ExpenseFilter without(String which) => ExpenseFilter(
    query: query,
    category: which == 'category' ? null : category,
    datePreset: which == 'date' ? DatePreset.all : datePreset,
    from: which == 'date' ? null : from,
    to: which == 'date' ? null : to,
    minAmount: which == 'min' ? null : minAmount,
    maxAmount: which == 'max' ? null : maxAmount,
    paidBy: which == 'paidBy' ? null : paidBy,
    splitMethod: which == 'split' ? null : splitMethod,
  );
}

class BookingFilter {
  /// Matches title, reference, notes or type.
  final String query;

  /// Booking types to show; empty means all types.
  final Set<String> types;
  final DateTime? from, to;

  const BookingFilter({
    this.query = '',
    this.types = const {},
    this.from,
    this.to,
  });

  bool get hasDates => from != null && to != null;
  bool get isEmpty => query.trim().isEmpty && types.isEmpty && !hasDates;

  BookingFilter copyWith({
    String? query,
    Set<String>? types,
    DateTime? from,
    DateTime? to,
    bool clearDates = false,
  }) => BookingFilter(
    query: query ?? this.query,
    types: types ?? this.types,
    from: clearDates ? null : from ?? this.from,
    to: clearDates ? null : to ?? this.to,
  );
}

/// Whether an activity has a start time.
enum TimeFilter {
  any('Any time'),
  timed('With a time'),
  untimed('Without a time');

  final String label;
  const TimeFilter(this.label);
}

class ActivityFilter {
  /// Matches title, location or notes.
  final String query;
  final DateTime? from, to;
  final TimeFilter time;

  const ActivityFilter({
    this.query = '',
    this.from,
    this.to,
    this.time = TimeFilter.any,
  });

  bool get hasDates => from != null && to != null;
  bool get isEmpty =>
      query.trim().isEmpty && !hasDates && time == TimeFilter.any;

  ActivityFilter copyWith({
    String? query,
    DateTime? from,
    DateTime? to,
    bool clearDates = false,
    TimeFilter? time,
  }) => ActivityFilter(
    query: query ?? this.query,
    from: clearDates ? null : from ?? this.from,
    to: clearDates ? null : to ?? this.to,
    time: time ?? this.time,
  );
}
