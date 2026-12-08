import 'trip_helpers.dart';

/// Result of a fuel cost estimate.
class FuelEstimate {
  final double distanceKm;
  final double litres;
  final double cost;

  const FuelEstimate(this.distanceKm, this.litres, this.cost);

  /// Cost per person, or the full cost when [people] is less than 1.
  double perPerson(int people) => people < 1 ? cost : cost / people;
}

/// litres = distance ÷ km per litre; cost = litres × price per litre.
/// A round trip doubles the distance.
FuelEstimate estimateFuel({
  required double distanceKm,
  required double kmPerLitre,
  required double pricePerLitre,
  bool roundTrip = false,
}) {
  final km = roundTrip ? distanceKm * 2 : distanceKm;
  final litres = km / kmPerLitre;
  return FuelEstimate(km, litres, litres * pricePerLitre);
}

/// Validates a field that must be a number greater than 0.
String? validatePositive(String? text, String what) {
  if (text == null || text.trim().isEmpty) return 'Enter $what';
  final value = parseAmount(text);
  if (value == null) return 'Enter a valid number';
  if (value <= 0) return 'Must be greater than 0';
  return null;
}

/// Validates the number of people sharing the fuel cost (whole number ≥ 1).
String? validatePeopleCount(String? text) {
  final value = int.tryParse(text?.trim() ?? '');
  if (value == null) return 'Enter a whole number';
  if (value < 1) return 'At least 1 person';
  return null;
}
