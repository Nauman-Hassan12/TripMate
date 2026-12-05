class ItineraryItem {
  final int? id;
  final int tripId;
  final String day, time, title, notes;
  ItineraryItem({
    this.id,
    required this.tripId,
    required this.day,
    required this.time,
    required this.title,
    required this.notes,
  });
  Map<String, dynamic> toMap() => {
    'id': id,
    'tripId': tripId,
    'day': day,
    'time': time,
    'title': title,
    'notes': notes,
  };
  factory ItineraryItem.fromMap(Map<String, dynamic> m) => ItineraryItem(
    id: m['id'],
    tripId: m['tripId'],
    day: m['day'],
    time: m['time'],
    title: m['title'],
    notes: m['notes'],
  );
}
