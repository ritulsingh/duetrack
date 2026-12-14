import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import '../diary/diary.dart';

/// Take-home pay and the day of the month it arrives.
typedef Salary = ({double amount, int payday});

/// Your salary, or null until you add it.
final salaryProvider = NotifierProvider<SalaryPref, Salary?>(SalaryPref.new);

class SalaryPref extends Notifier<Salary?> {
  static const _amount = 'duetrack.salary.amount', _day = 'duetrack.salary.payday';

  @override
  Salary? build() {
    SharedPreferences.getInstance().then((p) {
      final a = p.getDouble(_amount), d = p.getInt(_day);
      if (a != null && d != null) state = (amount: a, payday: d);
    });
    return null;
  }

  Future<void> set(Salary? v) async {
    final p = await SharedPreferences.getInstance();
    if (v == null || v.amount <= 0) {
      state = null;
      await p.remove(_amount);
      await p.remove(_day);
      return;
    }
    state = (amount: v.amount, payday: v.payday.clamp(1, 31));
    await p.setDouble(_amount, v.amount);
    await p.setInt(_day, state!.payday);
  }
}

/// Money that came in apart from salary: cash from family, a refund, etc.
typedef Received = ({String id, double amount, String from, DateTime date});

/// Everything you've marked as received, newest first.
final receivedProvider = NotifierProvider<ReceivedLog, List<Received>>(ReceivedLog.new);

class ReceivedLog extends Notifier<List<Received>> {
  static const _key = 'duetrack.received';

  @override
  List<Received> build() {
    SharedPreferences.getInstance().then((p) {
      final raw = p.getString(_key);
      if (raw == null) return;
      state = [
        for (final m in (jsonDecode(raw) as List).cast<Map<String, dynamic>>())
          (
            id: m['id'] as String,
            amount: (m['amount'] as num).toDouble(),
            from: m['from'] as String,
            date: DateTime.parse(m['date'] as String),
          ),
      ]..sort((a, b) => b.date.compareTo(a.date));
    });
    return const [];
  }

  Future<void> _save() async => (await SharedPreferences.getInstance()).setString(
    _key,
    jsonEncode([
      for (final r in state) {'id': r.id, 'amount': r.amount, 'from': r.from, 'date': r.date.toIso8601String()},
    ]),
  );

  Future<void> add(double amount, String from, DateTime date) async {
    final r = (id: DateTime.now().microsecondsSinceEpoch.toString(), amount: amount, from: from, date: date);
    state = [r, ...state]..sort((a, b) => b.date.compareTo(a.date));
    await _save();
  }

  Future<void> remove(String id) async {
    state = state.where((r) => r.id != id).toList();
    await _save();
  }

  /// Puts back an entry removed by mistake (Undo).
  Future<void> restore(Received r) async {
    state = [r, ...state]..sort((a, b) => b.date.compareTo(a.date));
    await _save();
  }
}

DateTime _payday(int year, int month, int day) {
  final last = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, day > last ? last : day);
}

/// The pay cycle today falls in: from the last payday up to the next one.
({DateTime start, DateTime end}) payCycle(int payday, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final thisMonth = _payday(now.year, now.month, payday);
  final start = today.isBefore(thisMonth) ? _payday(now.year, now.month - 1, payday) : thisMonth;
  return (start: start, end: _payday(start.year, start.month + 1, payday));
}

final _emiTag = RegExp(r'\bemi|loan', caseSensitive: false);

/// Where this pay cycle's salary goes.
typedef CashFlow = ({
  DateTime start,
  DateTime end,
  double salary,

  /// Money received since payday besides salary.
  double received,

  /// EMIs falling in this cycle, plus anything still unpaid from before.
  double emis,
  double emisLeft,

  /// Everyday spending logged since payday (EMI rows left out: they are
  /// counted from the loans instead).
  double spent,

  /// What is left to spend until the next payday; negative when short.
  double free,
  int daysLeft,
});

CashFlow cashFlow(
  Salary s,
  Ledger ledger,
  List<SpendEntry> entries,
  DateTime now, {
  List<Received> received = const [],
}) {
  final c = payCycle(s.payday, now);
  final today = DateTime(now.year, now.month, now.day);
  var emis = 0.0, emisLeft = 0.0;
  for (final d in ledger.dues) {
    if (d.title == 'Paid before DueTrack') continue;
    final day = DateTime(d.dueDate.year, d.dueDate.month, d.dueDate.day);
    final inCycle = !day.isBefore(c.start) && day.isBefore(c.end);
    final left = ledger.remainingFor(d);
    if (inCycle) {
      emis += d.amount;
      emisLeft += left;
    } else if (day.isBefore(c.start) && left > .005) {
      // Overdue from an earlier cycle: it still has to come out of this pay.
      emis += left;
      emisLeft += left;
    }
  }
  var spent = 0.0;
  for (final e in entries) {
    final day = DateTime(e.date.year, e.date.month, e.date.day);
    if (day.isBefore(c.start) || day.isAfter(today)) continue;
    if (_emiTag.hasMatch(e.category)) continue;
    spent += e.amount;
  }
  var got = 0.0;
  for (final r in received) {
    final day = DateTime(r.date.year, r.date.month, r.date.day);
    if (!day.isBefore(c.start) && !day.isAfter(today)) got += r.amount;
  }
  return (
    start: c.start,
    end: c.end,
    salary: s.amount,
    received: got,
    emis: emis,
    emisLeft: emisLeft,
    spent: spent,
    free: s.amount + got - emis - spent,
    daysLeft: c.end.difference(today).inDays,
  );
}
