/// Kinds of booking, in the order shown in the form.
const bookingTypes = ['Hotel', 'Bus', 'Flight', 'Train', 'Car', 'Other'];

/// A reservation or ticket for a trip, e.g. a hotel or a bus seat.
/// Money is tracked in Expenses, so a booking only stores the details.
class Booking {
  final int? id;
  final int tripId;
  final String type;
  final String title;

  /// Confirmation number, PNR or seat; empty when not known.
  final String reference;

  /// "yyyy-MM-dd", or empty when no date is set.
  final String date;

  /// "HH:mm", or empty when no time is set.
  final String time;
  final String notes;

  const Booking({
    this.id,
    required this.tripId,
    required this.type,
    required this.title,
    this.reference = '',
    this.date = '',
    this.time = '',
    this.notes = '',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'tripId': tripId,
    'type': type,
    'title': title,
    'reference': reference,
    'date': date,
    'time': time,
    'notes': notes,
  };

  factory Booking.fromMap(Map<String, dynamic> map) => Booking(
    id: map['id'] as int?,
    tripId: map['tripId'] as int,
    type: map['type'] as String,
    title: map['title'] as String,
    reference: (map['reference'] as String?) ?? '',
    date: (map['date'] as String?) ?? '',
    time: (map['time'] as String?) ?? '',
    notes: (map['notes'] as String?) ?? '',
  );
}

/// Bookings with a date come first, earliest first (then by time).
/// Bookings without a date go last, in the order they were added.
int compareBookings(Booking a, Booking b) {
  if (a.date.isEmpty != b.date.isEmpty) return a.date.isEmpty ? 1 : -1;
  final byDate = a.date.compareTo(b.date);
  if (byDate != 0) return byDate;
  final byTime = a.time.compareTo(b.time); // "" (no time) sorts first
  if (byTime != 0) return byTime;
  return (a.id ?? 0).compareTo(b.id ?? 0);
}
