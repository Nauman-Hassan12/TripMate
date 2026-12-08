import '../models/expense.dart';
import '../models/participant.dart';

/// Group expense maths. All amounts here are in paisa (1 PKR = 100 paisa)
/// as whole numbers, so shares always add up exactly with no rounding drift.

int toPaisa(double rupees) => (rupees * 100).round();
double toRupees(int paisa) => paisa / 100;

/// What one person paid, what their fair share was, and the difference.
class PersonBalance {
  final Participant person;
  int paid = 0;
  int share = 0;

  PersonBalance(this.person);

  /// Positive: others owe this person. Negative: this person owes others.
  int get net => paid - share;
}

/// One payment needed to settle up: [from] pays [to] [amount] paisa.
class Transfer {
  final Participant from;
  final Participant to;
  final int amount;

  const Transfer(this.from, this.to, this.amount);
}

/// Works out each person's balance from the trip's split expenses.
///
/// For every expense that has a payer and sharers:
///   - the payer is credited the full amount (they paid it), and
///   - each sharer is charged an equal share of it.
/// If the amount does not divide exactly, the leftover paisa go one each to
/// the first sharers, so the shares always add up to the full amount.
/// Expenses that are not split are ignored.
List<PersonBalance> computeBalances(
  List<Participant> people,
  List<Expense> expenses,
) {
  final byId = {
    for (final p in people)
      if (p.id != null) p.id!: PersonBalance(p),
  };
  for (final e in expenses.where((e) => e.isSplit)) {
    final payer = byId[e.paidBy];
    final sharers = e.sharedWith.where(byId.containsKey).toList();
    if (payer == null || sharers.isEmpty) continue; // cannot happen normally

    final total = toPaisa(e.amount);
    payer.paid += total;
    final base = total ~/ sharers.length;
    final leftover = total % sharers.length;
    for (var i = 0; i < sharers.length; i++) {
      byId[sharers[i]]!.share += base + (i < leftover ? 1 : 0);
    }
  }
  return byId.values.toList();
}

/// Turns balances into a short list of payments that settles everyone.
///
/// Simple greedy method: repeatedly let the person who owes the most pay the
/// person who is owed the most, as much as possible. Each step fully settles
/// at least one of the two, so there are at most (people - 1) payments.
List<Transfer> settleUp(List<PersonBalance> balances) {
  final owes = [
    for (final b in balances)
      if (b.net < 0) _Remaining(b.person, -b.net),
  ];
  final owed = [
    for (final b in balances)
      if (b.net > 0) _Remaining(b.person, b.net),
  ];
  owes.sort(_largestFirst);
  owed.sort(_largestFirst);

  final transfers = <Transfer>[];
  var i = 0, j = 0;
  while (i < owes.length && j < owed.length) {
    final amount = owes[i].amount < owed[j].amount
        ? owes[i].amount
        : owed[j].amount;
    transfers.add(Transfer(owes[i].person, owed[j].person, amount));
    owes[i].amount -= amount;
    owed[j].amount -= amount;
    if (owes[i].amount == 0) i++;
    if (owed[j].amount == 0) j++;
  }
  return transfers;
}

/// Largest amount first; equal amounts in the order people were added, so
/// the list of payments is always the same for the same data.
int _largestFirst(_Remaining a, _Remaining b) {
  final byAmount = b.amount.compareTo(a.amount);
  return byAmount != 0
      ? byAmount
      : (a.person.id ?? 0).compareTo(b.person.id ?? 0);
}

class _Remaining {
  final Participant person;
  int amount;
  _Remaining(this.person, this.amount);
}
