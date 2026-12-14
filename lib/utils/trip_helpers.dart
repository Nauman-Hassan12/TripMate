import 'package:intl/intl.dart';

/// Formats a PKR amount with thousands separators: 25000 -> "25,000",
/// 850.5 -> "850.50". Whole amounts show no decimals.
String formatMoney(double amount) {
  final whole = amount == amount.roundToDouble();
  return NumberFormat(whole ? '#,##0' : '#,##0.00', 'en_US').format(amount);
}

/// Text for an amount inside an edit field: 850.0 -> "850", 850.5 -> "850.5".
String amountInputText(double amount) => amount == amount.roundToDouble()
    ? amount.toStringAsFixed(0)
    : amount.toString();

/// Itinerary times are stored as 24-hour "HH:mm" text (e.g. "09:30") so they
/// sort correctly. Older entries may contain free text; those return null.
int? timeToMinutes(String text) {
  final m = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(text);
  if (m == null) return null;
  final h = int.parse(m.group(1)!), min = int.parse(m.group(2)!);
  return (h < 24 && min < 60) ? h * 60 + min : null;
}

String toStorageTime(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

/// "14:05" -> "2:05 PM"; empty or older free text is returned unchanged.
String formatActivityTime(String stored) {
  final minutes = timeToMinutes(stored);
  if (minutes == null) return stored;
  return DateFormat('h:mm a').format(DateTime(2000, 1, 1, 0, minutes));
}

/// Activities without a time come first in their day, then by time of day.
int compareActivityTimes(String a, String b) {
  if (a.isEmpty || b.isEmpty) return a.isEmpty ? (b.isEmpty ? 0 : -1) : 1;
  final ma = timeToMinutes(a), mb = timeToMinutes(b);
  if (ma != null && mb != null) return ma.compareTo(mb);
  if (ma != null) return -1;
  if (mb != null) return 1;
  return a.compareTo(b);
}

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

/// A split expense needs at least one person to share it.
String? validateSplit(int? paidBy, Iterable<int> sharedWith) =>
    (paidBy != null && sharedWith.isEmpty)
    ? 'Choose at least one person who shares this'
    : null;

/// Each person's share when [amount] is split equally between [people].
double equalShare(double amount, int people) =>
    people <= 0 ? 0 : amount / people;

String? validateEndDate(DateTime? start, DateTime? end) {
  if (end == null) return 'Pick an end date';
  if (start != null && end.isBefore(start)) {
    return 'End date cannot be before start date';
  }
  return null;
}

/// "1 trip", "3 trips"; [many] is for irregular words ("person", "people").
String plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';
