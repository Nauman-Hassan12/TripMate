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

/// Splits [total] paisa equally between [ids]. If it does not divide
/// exactly, the leftover paisa go one each to the first people, so the
/// shares always add up to the full amount.
Map<int, int> equalShares(int total, List<int> ids) {
  if (ids.isEmpty) return {};
  final base = total ~/ ids.length;
  final leftover = total % ids.length;
  return {
    for (var i = 0; i < ids.length; i++) ids[i]: base + (i < leftover ? 1 : 0),
  };
}

/// A percentage such as 33.33 as whole hundredths of a percent (3333),
/// so that "adds up to 100%" can be checked exactly (= 10000).
int toBasisPoints(double percent) => (percent * 100).round();

/// Splits [total] paisa by percentage. Each person first gets the rounded
/// down part of their percentage; the few paisa left over go to the people
/// with the largest remainders (ties: the order of [ids]). The result always
/// adds up to [total] exactly. The percentages must add up to 100.
Map<int, int> percentShares(
  int total,
  List<int> ids,
  Map<int, double> percents,
) {
  final shares = <int, int>{};
  final remainders = <int, int>{};
  var given = 0;
  for (final id in ids) {
    final raw = total * toBasisPoints(percents[id] ?? 0);
    shares[id] = raw ~/ 10000;
    remainders[id] = raw % 10000;
    given += shares[id]!;
  }
  final order = [...ids]
    ..sort((a, b) {
      final byRemainder = remainders[b]!.compareTo(remainders[a]!);
      return byRemainder != 0 ? byRemainder : ids.indexOf(a) - ids.indexOf(b);
    });
  for (var i = 0; given < total && i < order.length; i++, given++) {
    shares[order[i]] = shares[order[i]]! + 1;
  }
  return shares;
}

/// Each sharer's part of a split expense in paisa. The parts always add up
/// to the expense amount:
///   - equal: divided equally ([equalShares]);
///   - percentage: worked out from the saved percentages ([percentShares]);
///   - custom amount: the saved amounts.
/// If saved custom amounts or percentages are incomplete or do not add up
/// (which the form never allows), the expense is treated as an equal split
/// rather than giving totals that do not balance.
Map<int, int> expenseShares(Expense e) {
  final total = toPaisa(e.amount);
  final ids = e.sharedWith;
  switch (e.splitMethod) {
    case SplitMethod.amount:
      final ok =
          ids.every(e.shareAmounts.containsKey) &&
          ids.fold<int>(0, (s, id) => s + e.shareAmounts[id]!) == total;
      if (ok) return {for (final id in ids) id: e.shareAmounts[id]!};
    case SplitMethod.percent:
      final ok =
          ids.every(e.sharePercents.containsKey) &&
          ids.fold<int>(
                0,
                (s, id) => s + toBasisPoints(e.sharePercents[id]!),
              ) ==
              10000;
      if (ok) return percentShares(total, ids, e.sharePercents);
    case SplitMethod.equal:
      break;
  }
  return equalShares(total, ids);
}

/// Works out each person's balance from the trip's split expenses.
///
/// For every expense that has a payer and sharers:
///   - the payer is credited the full amount (they paid it), and
///   - each sharer is charged their part ([expenseShares]): equal, custom
///     amount or percentage.
/// The payer is only charged a part if they are one of the sharers.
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
    if (payer == null || !e.sharedWith.every(byId.containsKey)) {
      continue; // cannot happen: people in use cannot be removed
    }
    payer.paid += toPaisa(e.amount);
    expenseShares(e).forEach((id, part) => byId[id]!.share += part);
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
