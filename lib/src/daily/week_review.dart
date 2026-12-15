import '../data/models.dart';
import '../diary/diary.dart';
import '../sheets/spend_log.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// One week, Monday to Sunday: spending against last week, the gym, and
/// what's due in the seven days after it.
class WeekReview {
  final DateTime start, end; // end is the Sunday
  final double spent, lastWeek;
  final List<MapEntry<String, double>> top;
  final List<double> byDay; // Monday first, everyday spending
  final int gymDays;
  final List<({String name, double amount, DateTime date})> nextDues;

  const WeekReview({
    required this.start,
    required this.end,
    required this.spent,
    required this.lastWeek,
    required this.top,
    required this.byDay,
    required this.gymDays,
    required this.nextDues,
  });

  /// Change against last week as a fraction (-.2 is 20% less), or null.
  double? get change => lastWeek <= 0 ? null : (spent - lastWeek) / lastWeek;
  double get nextDueTotal => nextDues.fold(0.0, (t, d) => t + d.amount);
}

/// The week containing [now] (Sunday counts as the end of its week).
WeekReview weekReview(Ledger ledger, List<SpendEntry> entries, DateTime now) {
  final today = _day(now);
  final start = today.subtract(Duration(days: today.weekday - DateTime.monday));
  final end = start.add(const Duration(days: 6));
  final lastStart = start.subtract(const Duration(days: 7));
  var spent = 0.0, last = 0.0;
  final byDay = List<double>.filled(7, 0);
  final byCat = <String, double>{};
  for (final e in entries) {
    if (isEmiCategory(e.category)) continue;
    final d = _day(e.date);
    if (!d.isBefore(start) && !d.isAfter(end)) {
      spent += e.amount;
      byDay[d.difference(start).inDays] += e.amount;
      final k = e.category.trim().isEmpty ? 'Other' : e.category.trim();
      byCat[k] = (byCat[k] ?? 0) + e.amount;
    } else if (!d.isBefore(lastStart) && d.isBefore(start)) {
      last += e.amount;
    }
  }
  final gym = {
    for (final w in ledger.workouts)
      if (w.sets.isNotEmpty && !_day(w.date).isBefore(start) && !_day(w.date).isAfter(end)) _day(w.date),
  };
  final dueUntil = end.add(const Duration(days: 7));
  final next = [
    for (final d in ledger.openDues)
      if (d.title != 'Paid before DueTrack' && _day(d.dueDate).isAfter(end) && !_day(d.dueDate).isAfter(dueUntil))
        (name: ledger.account(d.accountId)?.name ?? d.title, amount: ledger.remainingFor(d), date: d.dueDate),
  ]..sort((a, b) => a.date.compareTo(b.date));
  return WeekReview(
    start: start,
    end: end,
    spent: spent,
    lastWeek: last,
    top: byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
    byDay: byDay,
    gymDays: gym.length,
    nextDues: next,
  );
}
