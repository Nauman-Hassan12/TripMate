/// One planned activity of a trip.
class ItineraryItem {
  final int? id;
  final int tripId;

  /// "Day 1", "Day 2"... Before v10 the user typed this label. It is still
  /// saved (worked out from [date]) so older data stays readable, but the
  /// screens use [date].
  final String day;

  /// Start time "HH:mm", '' for no time (older entries may hold free text).
  final String time;
  final String title;
  final String notes;

  /// The calendar date "yyyy-MM-dd" inside the trip, or '' when the
  /// activity is not scheduled yet (an old "Day" label that could not be
  /// matched to a trip date, or a date left outside after the trip moved).
  final String date;

  /// Optional end time "HH:mm", or ''.
  final String endTime;

  /// Optional place, e.g. "Attabad Lake".
  final String location;

  ItineraryItem({
    this.id,
    required this.tripId,
    required this.day,
    required this.time,
    required this.title,
    required this.notes,
    this.date = '',
    this.endTime = '',
    this.location = '',
  });

  bool get isScheduled => date.isNotEmpty;

  Map<String, dynamic> toMap() => {
    'id': id,
    'tripId': tripId,
    'day': day,
    'time': time,
    'title': title,
    'notes': notes,
    'date': date,
    'endTime': endTime,
    'location': location,
  };

  factory ItineraryItem.fromMap(Map<String, dynamic> m) => ItineraryItem(
    id: m['id'] as int?,
    tripId: m['tripId'] as int,
    day: m['day'] as String,
    time: m['time'] as String,
    title: m['title'] as String,
    notes: m['notes'] as String,
    date: (m['date'] as String?) ?? '',
    endTime: (m['endTime'] as String?) ?? '',
    location: (m['location'] as String?) ?? '',
  );
}
