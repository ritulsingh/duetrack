import '../data/models.dart';

/// Combines two copies of the ledger (this phone and the cloud) the first
/// time a phone links to an account, so nothing from either side is lost.
/// Items are matched by id; when both have the same id, [preferred] wins.
Ledger mergeLedgers(Ledger preferred, Ledger other) {
  List<T> union<T>(List<T> a, List<T> b, String Function(T) id) {
    final seen = {for (final x in a) id(x)};
    return [...a, ...b.where((x) => !seen.contains(id(x)))];
  }

  return Ledger(
    categories: union(preferred.categories, other.categories, (c) => c.id),
    accounts: union(preferred.accounts, other.accounts, (a) => a.id),
    dues: union(preferred.dues, other.dues, (d) => d.id),
    payments: union(preferred.payments, other.payments, (p) => p.id),
    reserve: preferred.reserve != 0 ? preferred.reserve : other.reserve,
    goals: union(preferred.goals, other.goals, (g) => g.id),
    workouts: union(preferred.workouts, other.workouts, (w) => w.id),
    body: union(preferred.body, other.body, (b) => b.id),
  );
}

/// True when the ledger holds anything the user entered.
bool hasUserData(Ledger l) =>
    l.accounts.isNotEmpty ||
    l.payments.isNotEmpty ||
    l.reserve != 0 ||
    l.goals.isNotEmpty ||
    l.workouts.isNotEmpty ||
    l.body.isNotEmpty;
