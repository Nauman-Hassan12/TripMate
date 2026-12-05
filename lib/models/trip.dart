class Trip {
  final int? id;
  final String name, destination, startDate, endDate;
  final double budget;
  const Trip({
    this.id,
    required this.name,
    required this.destination,
    required this.startDate,
    required this.endDate,
    required this.budget,
  });
  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'destination': destination,
    'startDate': startDate,
    'endDate': endDate,
    'budget': budget,
  };
  factory Trip.fromMap(Map<String, dynamic> m) => Trip(
    id: m['id'] as int?,
    name: m['name'],
    destination: m['destination'],
    startDate: m['startDate'],
    endDate: m['endDate'],
    budget: (m['budget'] as num).toDouble(),
  );
}
