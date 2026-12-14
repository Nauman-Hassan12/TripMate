import '../models/booking.dart';
import '../models/expense.dart';
import '../models/itinerary_item.dart';
import '../models/packing_item.dart';
import '../models/participant.dart';
import '../models/trip.dart';
import 'settlement.dart';
import 'trip_helpers.dart';

/// Number of days a trip lasts, counting both the first and last day
/// (10 Dec to 12 Dec = 3 days). Null if a date is missing or out of order.
int? tripDays(String startDate, String endDate) {
  final start = parseStorageDate(startDate), end = parseStorageDate(endDate);
  if (start == null || end == null || end.isBefore(start)) return null;
  // Compare as UTC dates so a daylight-saving change cannot lose a day.
  final s = DateTime.utc(start.year, start.month, start.day);
  final e = DateTime.utc(end.year, end.month, end.day);
  return e.difference(s).inDays + 1;
}

/// Money spent in one expense category.
class CategoryTotal {
  final String category;
  final double amount;

  /// Fraction of all spending, from 0 to 1.
  final double share;

  const CategoryTotal(this.category, this.amount, this.share);
}

/// Everything the trip overview shows, worked out from the saved data.
/// Kept separate from the screen so it can be unit tested.
class TripSummary {
  final int? days;
  final double budget;
  final double spent;
  final int expenseCount;
  final List<CategoryTotal> byCategory;
  final int activities;

  /// Activities without a date (see the itinerary's "Not scheduled").
  final int unscheduled;
  final int people;
  final int packed;
  final int packingTotal;
  final int bookings;

  /// The first booking that has a date (bookings are sorted by date).
  final Booking? firstBooking;

  /// Payments needed to settle the group (0 = settled), or null when no
  /// expense is split. Uses the same settle-up as the Balances screen.
  final int? settlePayments;

  const TripSummary({
    required this.days,
    required this.budget,
    required this.spent,
    required this.expenseCount,
    required this.byCategory,
    required this.activities,
    this.unscheduled = 0,
    required this.people,
    required this.packed,
    required this.packingTotal,
    required this.bookings,
    this.firstBooking,
    this.settlePayments,
  });

  double get remaining => budget - spent;
  bool get overBudget => spent > budget;

  /// Average spending per day of the trip, or null if the length is unknown.
  double? get perDay => days == null ? null : spent / days!;

  /// Budget per day, or null if the length is unknown.
  double? get budgetPerDay => days == null ? null : budget / days!;

  factory TripSummary.build({
    required Trip trip,
    List<Expense> expenses = const [],
    List<ItineraryItem> itinerary = const [],
    List<PackingItem> packing = const [],
    List<Booking> bookings = const [],
    List<Participant> people = const [],
  }) {
    final spent = expenses.fold<double>(0, (sum, e) => sum + e.amount);
    final totals = <String, double>{};
    for (final e in expenses) {
      totals[e.category] = (totals[e.category] ?? 0) + e.amount;
    }
    final byCategory =
        [
          for (final entry in totals.entries)
            CategoryTotal(
              entry.key,
              entry.value,
              spent == 0 ? 0 : entry.value / spent,
            ),
        ]..sort((a, b) {
          final byAmount = b.amount.compareTo(a.amount);
          return byAmount != 0 ? byAmount : a.category.compareTo(b.category);
        });
    final split = expenses.where((e) => e.isSplit).toList();
    final dated = [...bookings.where((b) => b.date.isNotEmpty)]
      ..sort(compareBookings);
    return TripSummary(
      days: tripDays(trip.startDate, trip.endDate),
      budget: trip.budget,
      spent: spent,
      expenseCount: expenses.length,
      byCategory: byCategory,
      activities: itinerary.length,
      unscheduled: itinerary.where((i) => !i.isScheduled).length,
      people: people.length,
      packed: packing.where((i) => i.packed).length,
      packingTotal: packing.length,
      bookings: bookings.length,
      firstBooking: dated.isEmpty ? null : dated.first,
      settlePayments: split.isEmpty
          ? null
          : settleUp(computeBalances(people, split)).length,
    );
  }
}

enum TripPhase { upcoming, ongoing, finished }

/// Where a trip is in time, with a short friendly label.
class TripStatus {
  final TripPhase phase;
  final String label;

  const TripStatus(this.phase, this.label);
}

DateTime _dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// "In 12 days", "Starts tomorrow", "Starts today", "Day 2 of 4" or
/// "Finished". Null when the trip's dates are not set.
TripStatus? tripStatus(Trip trip, DateTime today) {
  final start = parseStorageDate(trip.startDate);
  final end = parseStorageDate(trip.endDate);
  final days = tripDays(trip.startDate, trip.endDate);
  if (start == null || end == null || days == null) return null;
  final now = _dateOnly(today);
  final s = _dateOnly(start), e = _dateOnly(end);
  if (now.isBefore(s)) {
    final until = s.difference(now).inDays;
    return TripStatus(
      TripPhase.upcoming,
      until == 1 ? 'Starts tomorrow' : 'In $until days',
    );
  }
  if (now.isAfter(e)) return const TripStatus(TripPhase.finished, 'Finished');
  final dayNo = now.difference(s).inDays + 1;
  return TripStatus(
    TripPhase.ongoing,
    dayNo == 1 ? 'Starts today' : 'Day $dayNo of $days',
  );
}

/// Home screen order: trips happening now, then upcoming trips (soonest
/// first), then finished trips (most recent first), then trips without
/// dates (newest first).
int compareTripsForHome(Trip a, Trip b, DateTime today) {
  int rank(Trip t) => switch (tripStatus(t, today)?.phase) {
    TripPhase.ongoing => 0,
    TripPhase.upcoming => 1,
    TripPhase.finished => 2,
    null => 3,
  };
  final byRank = rank(a).compareTo(rank(b));
  if (byRank != 0) return byRank;
  final newest = (b.id ?? 0).compareTo(a.id ?? 0);
  return switch (rank(a)) {
    0 || 1 =>
      a.startDate.compareTo(b.startDate) != 0
          ? a.startDate.compareTo(b.startDate)
          : newest,
    2 =>
      b.endDate.compareTo(a.endDate) != 0
          ? b.endDate.compareTo(a.endDate)
          : newest,
    _ => newest,
  };
}
