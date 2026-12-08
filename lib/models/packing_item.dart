/// Groups shown on the packing list, in this order.
const packingCategories = [
  'Clothes',
  'Toiletries',
  'Documents',
  'Electronics',
  'Medicine',
  'Other',
];

/// Common items offered by "Add common items", so the list is not empty.
const commonPackingItems = [
  ('CNIC / ID card', 'Documents'),
  ('Cash and cards', 'Documents'),
  ('Phone charger', 'Electronics'),
  ('Power bank', 'Electronics'),
  ('Warm jacket', 'Clothes'),
  ('Extra clothes', 'Clothes'),
  ('Toothbrush and toothpaste', 'Toiletries'),
  ('Sunscreen', 'Toiletries'),
  ('First aid kit', 'Medicine'),
  ('Water bottle', 'Other'),
];

/// One thing to take on a trip, ticked off once it is packed.
class PackingItem {
  final int? id;
  final int tripId;
  final String name;
  final String category;
  final bool packed;

  const PackingItem({
    this.id,
    required this.tripId,
    required this.name,
    required this.category,
    this.packed = false,
  });

  PackingItem copyWith({String? name, String? category, bool? packed}) =>
      PackingItem(
        id: id,
        tripId: tripId,
        name: name ?? this.name,
        category: category ?? this.category,
        packed: packed ?? this.packed,
      );

  /// SQLite has no boolean type, so packed is stored as 0 or 1.
  Map<String, dynamic> toMap() => {
    'id': id,
    'tripId': tripId,
    'name': name,
    'category': category,
    'packed': packed ? 1 : 0,
  };

  factory PackingItem.fromMap(Map<String, dynamic> map) => PackingItem(
    id: map['id'] as int?,
    tripId: map['tripId'] as int,
    name: map['name'] as String,
    category: map['category'] as String,
    packed: (map['packed'] as int) == 1,
  );
}
