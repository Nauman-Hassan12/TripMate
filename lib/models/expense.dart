const expenseCategories = [
  'Food',
  'Transport',
  'Accommodation',
  'Shopping',
  'Activities',
  'Other',
];

class Expense {
  final int? id;
  final int tripId;
  final String title;
  final double amount;
  final String category;
  final String date;
  final String notes;

  /// Participant id of the person who paid, or null if the expense is not
  /// split (a personal expense, or one recorded before splitting existed).
  final int? paidBy;

  /// Participant ids of the people sharing this expense equally.
  /// Stored in the separate `expense_shares` table, not in `expenses`.
  final List<int> sharedWith;

  Expense({
    this.id,
    required this.tripId,
    required this.title,
    required this.amount,
    required this.category,
    required this.date,
    this.notes = '',
    this.paidBy,
    this.sharedWith = const [],
  });

  bool get isSplit => paidBy != null && sharedWith.isNotEmpty;

  /// Columns of the `expenses` table (sharedWith is saved separately).
  Map<String, dynamic> toMap() => {
    'id': id,
    'tripId': tripId,
    'title': title,
    'amount': amount,
    'category': category,
    'date': date,
    'notes': notes,
    'paidBy': paidBy,
  };

  factory Expense.fromMap(
    Map<String, dynamic> map, {
    List<int> sharedWith = const [],
  }) => Expense(
    id: map['id'] as int?,
    tripId: map['tripId'] as int,
    title: map['title'] as String,
    amount: (map['amount'] as num).toDouble(),
    category: map['category'] as String,
    date: map['date'] as String,
    notes: (map['notes'] as String?) ?? '',
    paidBy: map['paidBy'] as int?,
    sharedWith: sharedWith,
  );
}
