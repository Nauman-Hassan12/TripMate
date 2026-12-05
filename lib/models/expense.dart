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

  Expense({
    this.id,
    required this.tripId,
    required this.title,
    required this.amount,
    required this.category,
    required this.date,
    this.notes = '',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'tripId': tripId,
    'title': title,
    'amount': amount,
    'category': category,
    'date': date,
    'notes': notes,
  };

  factory Expense.fromMap(Map<String, dynamic> map) => Expense(
    id: map['id'] as int?,
    tripId: map['tripId'] as int,
    title: map['title'] as String,
    amount: (map['amount'] as num).toDouble(),
    category: map['category'] as String,
    date: map['date'] as String,
    notes: (map['notes'] as String?) ?? '',
  );
}
