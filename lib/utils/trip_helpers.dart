import 'package:intl/intl.dart';

/// Formats a PKR amount with thousands separators, e.g. 25000 -> "25,000".
String formatMoney(double amount) => amount
    .toStringAsFixed(0)
    .replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (m) => ',');

/// Trip dates are stored as "yyyy-MM-dd" text in SQLite.
String toStorageDate(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

/// Returns null for text that is not a stored date. Trips created before
/// date pickers were added may contain free text such as "Not set".
DateTime? parseStorageDate(String text) =>
    RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)
    ? DateTime.tryParse(text)
    : null;

/// Shows a stored date as e.g. "10 Dec 2026"; older free text is shown as-is.
String formatTripDate(String stored) {
  final date = parseStorageDate(stored);
  return date == null ? stored : DateFormat('d MMM yyyy').format(date);
}

/// Orders itinerary day labels by their number, so "Day 2" comes before
/// "Day 10" (plain text sorting would put "Day 10" first). Labels without
/// a number are compared as text and placed after numbered days.
int compareDayLabels(String a, String b) {
  final numA = int.tryParse(RegExp(r'\d+').firstMatch(a)?.group(0) ?? '');
  final numB = int.tryParse(RegExp(r'\d+').firstMatch(b)?.group(0) ?? '');
  if (numA != null && numB != null && numA != numB) {
    return numA.compareTo(numB);
  }
  if (numA != null && numB == null) return -1;
  if (numA == null && numB != null) return 1;
  return a.toLowerCase().compareTo(b.toLowerCase());
}

String? validateRequired(String? value, String fieldName) =>
    (value == null || value.trim().isEmpty) ? 'Enter $fieldName' : null;

/// Accepts plain numbers and numbers with commas, e.g. "25,000".
double? parseAmount(String text) {
  final value = double.tryParse(text.trim().replaceAll(',', ''));
  return (value == null || !value.isFinite) ? null : value;
}

String? validateBudget(String? text) {
  if (text == null || text.trim().isEmpty) return 'Enter a budget';
  final value = parseAmount(text);
  if (value == null) return 'Enter a valid number';
  if (value < 0) return 'Budget cannot be negative';
  return null;
}

String? validateExpenseAmount(String? text) {
  if (text == null || text.trim().isEmpty) return 'Enter an amount';
  final value = parseAmount(text);
  if (value == null) return 'Enter a valid number';
  if (value <= 0) return 'Amount must be greater than 0';
  return null;
}

String? validateEndDate(DateTime? start, DateTime? end) {
  if (end == null) return 'Pick an end date';
  if (start != null && end.isBefore(start)) {
    return 'End date cannot be before start date';
  }
  return null;
}
