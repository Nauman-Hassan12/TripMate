class Trip {
  final int? id;
  final String name, destination, startDate, endDate;
  final double budget;

  /// Path of the trip's cover photo inside the app's own folder, or null
  /// to show the painted landscape instead.
  final String? photoPath;

  const Trip({
    this.id,
    required this.name,
    required this.destination,
    required this.startDate,
    required this.endDate,
    required this.budget,
    this.photoPath,
  });

  /// A copy with a different photo. Pass null to remove the photo.
  Trip withPhoto(String? path) => Trip(
    id: id,
    name: name,
    destination: destination,
    startDate: startDate,
    endDate: endDate,
    budget: budget,
    photoPath: path,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'destination': destination,
    'startDate': startDate,
    'endDate': endDate,
    'budget': budget,
    'photoPath': photoPath,
  };

  factory Trip.fromMap(Map<String, dynamic> m) => Trip(
    id: m['id'] as int?,
    name: m['name'],
    destination: m['destination'],
    startDate: m['startDate'],
    endDate: m['endDate'],
    budget: (m['budget'] as num).toDouble(),
    photoPath: m['photoPath'] as String?,
  );
}
