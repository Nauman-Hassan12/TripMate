/// A person who shares the costs of a trip (used for group expense splitting).
class Participant {
  final int? id;
  final int tripId;
  final String name;

  const Participant({this.id, required this.tripId, required this.name});

  Map<String, dynamic> toMap() => {'id': id, 'tripId': tripId, 'name': name};

  factory Participant.fromMap(Map<String, dynamic> map) => Participant(
    id: map['id'] as int?,
    tripId: map['tripId'] as int,
    name: map['name'] as String,
  );
}
