import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import '../diary/diary.dart';
import 'spend_log.dart';

/// Salary and money received, as saved on this phone, plus the hooks cloud
/// sync uses to copy them to the signed-in account.
class CashflowStore {
  static const _stamp = 'duetrack.cashflow.stamp';
  static const _amount = 'duetrack.salary.amount', _day = 'duetrack.salary.payday';
  static const _received = 'duetrack.received';

  /// Lent/owed and subscriptions ride along in the same synced document.
  static const _lists = {'debts': 'duetrack.debts', 'subs': 'duetrack.subs'};

  /// Set by cloud sync: called after every change made on this phone.
  static void Function(Map<String, dynamic> data, int stamp)? onLocalChange;

  static Future<int> stamp() async => (await SharedPreferences.getInstance()).getInt(_stamp) ?? 0;

  /// Everything as one JSON-ready map: `{salary: {amount, payday}?, received: [...]}`.
  static Future<Map<String, dynamic>> read() async {
    final p = await SharedPreferences.getInstance();
    final a = p.getDouble(_amount), d = p.getInt(_day);
    final raw = p.getString(_received);
    return {
      'salary': a == null || d == null ? null : {'amount': a, 'payday': d},
      'received': raw == null ? <dynamic>[] : jsonDecode(raw) as List,
      for (final e in _lists.entries) e.key: jsonDecode(p.getString(e.value) ?? '[]') as List,
    };
  }

  static bool hasData(Map<String, dynamic> d) =>
      d['salary'] != null ||
      [
        for (final k in ['received', ..._lists.keys]) (d[k] as List?)?.isNotEmpty ?? false,
      ].any((v) => v);

  /// Saves a copy from the cloud on this phone (no upload back).
  static Future<void> write(Map<String, dynamic> d, int stamp) async {
    final p = await SharedPreferences.getInstance();
    final s = d['salary'] as Map?;
    if (s == null) {
      await p.remove(_amount);
      await p.remove(_day);
    } else {
      await p.setDouble(_amount, (s['amount'] as num).toDouble());
      await p.setInt(_day, (s['payday'] as num).toInt());
    }
    await p.setString(_received, jsonEncode(d['received'] ?? const []));
    for (final e in _lists.entries) {
      await p.setString(e.value, jsonEncode(d[e.key] ?? const []));
    }
    await p.setInt(_stamp, stamp);
  }

  /// Marks a change made here, so it wins over older copies and gets uploaded.
  static Future<void> changed() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (await SharedPreferences.getInstance()).setInt(_stamp, now);
    onLocalChange?.call(await read(), now);
  }
}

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
    } else {
      state = (amount: v.amount, payday: v.payday.clamp(1, 31));
      await p.setDouble(_amount, v.amount);
      await p.setInt(_day, state!.payday);
    }
    await CashflowStore.changed();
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

  Future<void> _save() async => (await SharedPreferences.getInstance())
      .setString(
        _key,
        jsonEncode([
          for (final r in state) {'id': r.id, 'amount': r.amount, 'from': r.from, 'date': r.date.toIso8601String()},
        ]),
      )
      .then((_) => CashflowStore.changed());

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

  /// The part of [spent] from today.
  double spentToday,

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
  var spent = 0.0, spentToday = 0.0;
  for (final e in entries) {
    final day = DateTime(e.date.year, e.date.month, e.date.day);
    if (day.isBefore(c.start) || day.isAfter(today)) continue;
    if (isEmiCategory(e.category)) continue;
    spent += e.amount;
    if (day == today) spentToday += e.amount;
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
    spentToday: spentToday,
    free: s.amount + got - emis - spent,
    daysLeft: c.end.difference(today).inDays,
  );
}

/// Today's share of what's left till payday: what was free this morning,
/// split evenly over the days to payday. Spend less today and every day
/// after gets a little more.
typedef SafeToday = ({double daily, double spent, double left, int days});

SafeToday safeToday(CashFlow f) {
  final days = f.daysLeft < 1 ? 1 : f.daysLeft;
  final morning = f.free + f.spentToday;
  final daily = morning <= 0 ? 0.0 : morning / days;
  return (daily: daily, spent: f.spentToday, left: daily - f.spentToday, days: days);
}

/// What a later [day] can expect, if nothing more is spent today.
double safeOn(CashFlow f, DateTime day, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final d = DateTime(day.year, day.month, day.day);
  if (!d.isBefore(f.end)) return 0;
  if (!d.isAfter(today)) return safeToday(f).daily;
  final rest = f.daysLeft - 1;
  return f.free <= 0 || rest < 1 ? 0 : f.free / rest;
}
