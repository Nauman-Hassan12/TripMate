const expenseCategories = [
  'Food',
  'Transport',
  'Accommodation',
  'Shopping',
  'Activities',
  'Other',
];

/// How a split expense is divided between the people sharing it.
enum SplitMethod {
  /// Everyone pays the same (the leftover paisa go to the first people).
  equal('equal', 'Equal'),

  /// Each person's exact amount is typed in.
  amount('amount', 'Custom amount'),

  /// Each person pays a percentage; the percentages add up to 100.
  percent('percent', 'Percentage');

  /// The text stored in the `expenses.splitMethod` column.
  final String code;
  final String label;

  const SplitMethod(this.code, this.label);

  /// Unknown or missing values (older rows) count as an equal split.
  static SplitMethod fromCode(String? code) => SplitMethod.values.firstWhere(
    (m) => m.code == code,
    orElse: () => SplitMethod.equal,
  );
}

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

  /// Participant ids of the people sharing this expense.
  /// Stored in the separate `expense_shares` table, not in `expenses`.
  final List<int> sharedWith;

  /// How the expense is divided. Older expenses are equal splits.
  final SplitMethod splitMethod;

  /// For [SplitMethod.amount]: each sharer's part in paisa (1 PKR = 100).
  /// Saved in `expense_shares.amount`.
  final Map<int, int> shareAmounts;

  /// For [SplitMethod.percent]: each sharer's percentage, e.g. 33.5.
  /// Saved in `expense_shares.percent`.
  final Map<int, double> sharePercents;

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
    this.splitMethod = SplitMethod.equal,
    this.shareAmounts = const {},
    this.sharePercents = const {},
  });

  bool get isSplit => paidBy != null && sharedWith.isNotEmpty;

  /// Columns of the `expenses` table (the shares are saved separately).
  Map<String, dynamic> toMap() => {
    'id': id,
    'tripId': tripId,
    'title': title,
    'amount': amount,
    'category': category,
    'date': date,
    'notes': notes,
    'paidBy': paidBy,
    'splitMethod': splitMethod.code,
  };

  factory Expense.fromMap(
    Map<String, dynamic> map, {
    List<int> sharedWith = const [],
    Map<int, int> shareAmounts = const {},
    Map<int, double> sharePercents = const {},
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
    splitMethod: SplitMethod.fromCode(map['splitMethod'] as String?),
    shareAmounts: shareAmounts,
    sharePercents: sharePercents,
  );
}
