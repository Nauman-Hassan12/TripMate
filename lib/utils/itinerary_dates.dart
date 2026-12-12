import 'package:intl/intl.dart';

import '../models/itinerary_item.dart';
import '../models/trip.dart';
import 'trip_helpers.dart';

/// Date logic for the calendar itinerary. Pure functions, unit tested.

DateTime _utc(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Every date of a trip, first to last. Empty when the dates are not set.
List<DateTime> tripDates(String startDate, String endDate) {
  final start = parseStorageDate(startDate), end = parseStorageDate(endDate);
  if (start == null || end == null || end.isBefore(start)) return [];
  final s = _utc(start), e = _utc(end);
  return [
    for (var d = s; !d.isAfter(e); d = d.add(const Duration(days: 1)))
      DateTime(d.year, d.month, d.day),
  ];
}

/// Day number of [date] in the trip (first day = 1), or null when the date
/// is missing or outside the trip.
int? dayNumber(String date, String startDate, String endDate) {
  final d = parseStorageDate(date), start = parseStorageDate(startDate);
  final end = parseStorageDate(endDate);
  if (d == null || start == null || end == null) return null;
  if (d.isBefore(start) || d.isAfter(end)) return null;
  return _utc(d).difference(_utc(start)).inDays + 1;
}

/// The "Day N" label saved with an activity, or '' if not in the trip.
String dayLabelFor(String date, Trip trip) {
  final n = dayNumber(date, trip.startDate, trip.endDate);
  return n == null ? '' : 'Day $n';
}

/// Maps an old typed label to a real date when it is safe to do so:
/// "Day 3", "day3" or just "3" for a trip with at least 3 days.
/// Anything else (e.g. "Arrival", "Day 9" on a 5-day trip, or a trip with
/// no dates) returns '' so the activity stays unscheduled, never guessed.
String legacyDayToDate(String label, String startDate, String endDate) {
  final m = RegExp(
    r'^\s*(?:day\s*)?(\d{1,3})\s*$',
    caseSensitive: false,
  ).firstMatch(label);
  if (m == null) return '';
  final n = int.parse(m.group(1)!);
  final dates = tripDates(startDate, endDate);
  if (n < 1 || n > dates.length) return '';
  return toStorageDate(dates[n - 1]);
}

/// Activities in calendar order: by date (unscheduled last), then timed
/// activities by start time, then those without a time; ties by end time
/// and then by the order they were added, so the order never jumps around.
int compareActivities(ItineraryItem a, ItineraryItem b) {
  if (a.date.isEmpty != b.date.isEmpty) return a.date.isEmpty ? 1 : -1;
  final byDate = a.date.compareTo(b.date);
  if (byDate != 0) return byDate;
  final ma = timeToMinutes(a.time), mb = timeToMinutes(b.time);
  final timedA = a.time.isNotEmpty, timedB = b.time.isNotEmpty;
  if (timedA != timedB) return timedA ? -1 : 1;
  if (ma != null && mb != null && ma != mb) return ma.compareTo(mb);
  if (ma == null && mb == null && a.time != b.time) {
    return a.time.compareTo(b.time); // older free-text times
  }
  if (ma != null && mb == null) return -1;
  if (ma == null && mb != null) return 1;
  final byEnd = a.endTime.compareTo(b.endTime);
  if (byEnd != 0) return byEnd;
  return (a.id ?? 0).compareTo(b.id ?? 0);
}

/// Scheduled activities whose date falls outside new trip dates, e.g.
/// after the trip was shortened or moved.
List<ItineraryItem> activitiesOutside(
  List<ItineraryItem> items,
  String startDate,
  String endDate,
) => [
  for (final i in items)
    if (i.isScheduled && dayNumber(i.date, startDate, endDate) == null) i,
];

/// "Tuesday, 22 December".
String formatDayHeading(DateTime d) => DateFormat('EEEE, d MMMM').format(d);

/// "9:00 AM – 11:30 AM", "9:00 AM", or ''.
String activityTimeRange(ItineraryItem i) => [
  if (i.time.isNotEmpty) formatActivityTime(i.time),
  if (i.endTime.isNotEmpty) formatActivityTime(i.endTime),
].join(' – ');

/// An end time must not be before the start time.
String? validateEndTime(String start, String end) {
  final s = timeToMinutes(start), e = timeToMinutes(end);
  if (e == null) return null;
  if (s == null) return 'Set a start time first';
  return e < s ? 'End time cannot be before the start time' : null;
}
