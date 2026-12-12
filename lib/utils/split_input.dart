import '../models/expense.dart';
import 'settlement.dart';
import 'trip_helpers.dart';

/// Checks for the custom-amount and percentage boxes in the expense form.
/// Kept apart from the form so the rules can be unit tested.

/// A typed share in rupees as paisa. Empty counts as 0.
/// Null when the text is not a valid amount or is negative.
int? parseShareAmount(String text) {
  if (text.trim().isEmpty) return 0;
  final value = parseAmount(text);
  if (value == null || value < 0) return null;
  return toPaisa(value);
}

/// A typed percentage in hundredths of a percent (50 -> 5000). Empty
/// counts as 0. Null when it is not a number or is outside 0–100.
int? parsePercent(String text) {
  final t = text.trim().replaceAll('%', '');
  if (t.isEmpty) return 0;
  final value = double.tryParse(t);
  if (value == null || !value.isFinite || value < 0 || value > 100) {
    return null;
  }
  return toBasisPoints(value);
}

String? validateShareAmount(String? text) {
  final t = (text ?? '').trim();
  if (t.isNotEmpty && parseAmount(t) == null) return 'Enter a valid amount';
  if (parseShareAmount(t) == null) return 'Cannot be negative';
  return null;
}

String? validatePercent(String? text) {
  final t = (text ?? '').trim().replaceAll('%', '');
  if (t.isNotEmpty && double.tryParse(t) == null) return 'Enter a percentage';
  if (parsePercent(t) == null) return 'Must be 0–100';
  return null;
}

/// "PKR 500" from paisa, without trailing ".00" for whole rupees.
String paisaText(int paisa) => 'PKR ${formatMoney(toRupees(paisa))}';

/// The live line under the custom amounts, e.g.
/// "PKR 500 remaining to allocate." Null when the input cannot be read yet.
String? amountAllocationStatus(int totalPaisa, Iterable<String> typed) {
  var allocated = 0;
  for (final t in typed) {
    final p = parseShareAmount(t);
    if (p == null) return null;
    allocated += p;
  }
  final left = totalPaisa - allocated;
  if (left > 0) return '${paisaText(left)} remaining to allocate.';
  if (left < 0) {
    return 'Allocated amounts exceed the expense by ${paisaText(-left)}.';
  }
  return 'Fully allocated.';
}

/// "Total allocated: 80%". Null when a box cannot be read yet.
String? percentAllocationStatus(Iterable<String> typed) {
  final total = _sumPercent(typed);
  return total == null ? null : 'Total allocated: ${percentText(total)}%';
}

int? _sumPercent(Iterable<String> typed) {
  var total = 0;
  for (final t in typed) {
    final p = parsePercent(t);
    if (p == null) return null;
    total += p;
  }
  return total;
}

/// 5000 -> "50", 3333 -> "33.33".
String percentText(int basisPoints) {
  final whole = basisPoints ~/ 100, rest = basisPoints % 100;
  return rest == 0
      ? '$whole'
      : '$whole.${rest.toString().padLeft(2, '0')}'.replaceAll(
          RegExp(r'0$'),
          '',
        );
}

/// The error shown when saving a custom or percentage split whose boxes
/// do not add up. Null when the split is fine (or is an equal split).
String? validateAllocation(
  SplitMethod method,
  int totalPaisa,
  Iterable<String> typed,
) {
  switch (method) {
    case SplitMethod.equal:
      return null;
    case SplitMethod.amount:
      final status = amountAllocationStatus(totalPaisa, typed);
      if (status == null) return 'Fix the amounts above';
      return status == 'Fully allocated.' ? null : status;
    case SplitMethod.percent:
      final total = _sumPercent(typed);
      if (total == null) return 'Fix the percentages above';
      return total == 10000
          ? null
          : 'Percentages must add up to 100% (now ${percentText(total)}%).';
  }
}

/// Starting values when switching to custom amounts: the equal split.
Map<int, String> equalAmountTexts(int totalPaisa, List<int> ids) => {
  for (final MapEntry(key: id, value: p) in equalShares(
    totalPaisa,
    ids,
  ).entries)
    id: amountInputText(toRupees(p)),
};

/// Starting values when switching to percentages: as equal as possible in
/// hundredths of a percent, adding up to exactly 100.
Map<int, String> equalPercentTexts(List<int> ids) => {
  for (final MapEntry(key: id, value: bp) in equalShares(10000, ids).entries)
    id: percentText(bp),
};
