import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cashflow.dart';

// ------------------------------------------------------------ Lent and owed

/// Money between you and someone else. [theyOwe] is true when you lent it.
typedef Debt = ({String id, String person, double amount, bool theyOwe, DateTime date, String note});

Map<String, dynamic> _debtJson(Debt d) => {
  'id': d.id,
  'person': d.person,
  'amount': d.amount,
  'theyOwe': d.theyOwe,
  'date': d.date.toIso8601String(),
  'note': d.note,
};

Debt _debtFrom(Map<String, dynamic> m) => (
  id: m['id'] as String,
  person: m['person'] as String,
  amount: (m['amount'] as num).toDouble(),
  theyOwe: m['theyOwe'] as bool? ?? true,
  date: DateTime.parse(m['date'] as String),
  note: m['note'] as String? ?? '',
);

/// Open debts, newest first. Settled ones are removed.
final debtsProvider = NotifierProvider<DebtLog, List<Debt>>(DebtLog.new);

class DebtLog extends Notifier<List<Debt>> {
  static const key = 'duetrack.debts';

  @override
  List<Debt> build() {
    SharedPreferences.getInstance().then((p) {
      final raw = p.getString(key);
      if (raw == null) return;
      state = [for (final m in (jsonDecode(raw) as List).cast<Map>()) _debtFrom(Map<String, dynamic>.from(m))]
        ..sort((a, b) => b.date.compareTo(a.date));
    });
    return const [];
  }

  Future<void> _save() async {
    await (await SharedPreferences.getInstance()).setString(key, jsonEncode([for (final d in state) _debtJson(d)]));
    await CashflowStore.changed();
  }

  Future<void> add({
    required String person,
    required double amount,
    required bool theyOwe,
    DateTime? date,
    String note = '',
  }) {
    final d = (
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      person: person.trim(),
      amount: amount,
      theyOwe: theyOwe,
      date: date ?? DateTime.now(),
      note: note.trim(),
    );
    state = [d, ...state];
    return _save();
  }

  /// Part of it came back (or was paid): what's left stays open.
  Future<void> reduce(String id, double by) {
    state = [
      for (final d in state)
        if (d.id != id)
          d
        else if (d.amount - by > .5)
          (id: d.id, person: d.person, amount: d.amount - by, theyOwe: d.theyOwe, date: d.date, note: d.note),
    ];
    return _save();
  }

  Future<void> remove(String id) {
    state = state.where((d) => d.id != id).toList();
    return _save();
  }

  Future<void> restore(Debt d) {
    state = [d, ...state.where((x) => x.id != d.id)]..sort((a, b) => b.date.compareTo(a.date));
    return _save();
  }
}

/// Per person: positive when they owe you, negative when you owe them.
Map<String, double> balances(List<Debt> debts) {
  final out = <String, double>{};
  for (final d in debts) {
    final k = d.person;
    out[k] = (out[k] ?? 0) + (d.theyOwe ? d.amount : -d.amount);
  }
  out.removeWhere((_, v) => v.abs() < .5);
  return out;
}

// ------------------------------------------------------------ Subscriptions

/// Something that renews by itself. [month] is null for monthly ones, else
/// the month (1–12) a yearly one renews in.
typedef Sub = ({String id, String name, double amount, int day, int? month});

Map<String, dynamic> _subJson(Sub s) => {
  'id': s.id,
  'name': s.name,
  'amount': s.amount,
  'day': s.day,
  'month': s.month,
};

Sub _subFrom(Map<String, dynamic> m) => (
  id: m['id'] as String,
  name: m['name'] as String,
  amount: (m['amount'] as num).toDouble(),
  day: (m['day'] as num).toInt(),
  month: (m['month'] as num?)?.toInt(),
);

final subsProvider = NotifierProvider<SubList, List<Sub>>(SubList.new);

class SubList extends Notifier<List<Sub>> {
  static const key = 'duetrack.subs';

  @override
  List<Sub> build() {
    SharedPreferences.getInstance().then((p) {
      final raw = p.getString(key);
      if (raw == null) return;
      state = [for (final m in (jsonDecode(raw) as List).cast<Map>()) _subFrom(Map<String, dynamic>.from(m))];
    });
    return const [];
  }

  Future<void> _save() async {
    await (await SharedPreferences.getInstance()).setString(key, jsonEncode([for (final s in state) _subJson(s)]));
    await CashflowStore.changed();
  }

  Future<void> put({String? id, required String name, required double amount, required int day, int? month}) {
    final s = (
      id: id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim(),
      amount: amount,
      day: day.clamp(1, 31),
      month: month,
    );
    state = [...state.where((x) => x.id != s.id), s];
    return _save();
  }

  Future<void> remove(String id) {
    state = state.where((s) => s.id != id).toList();
    return _save();
  }

  Future<void> restore(Sub s) {
    state = [...state.where((x) => x.id != s.id), s];
    return _save();
  }
}

DateTime _on(int year, int month, int day) {
  final last = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, day > last ? last : day);
}

/// The next day [s] charges, today included.
DateTime nextCharge(Sub s, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  if (s.month == null) {
    final d = _on(today.year, today.month, s.day);
    return d.isBefore(today) ? _on(today.year, today.month + 1, s.day) : d;
  }
  final d = _on(today.year, s.month!, s.day);
  return d.isBefore(today) ? _on(today.year + 1, s.month!, s.day) : d;
}

/// What subscriptions cost in a month, yearly ones spread over twelve.
double monthlyCost(List<Sub> subs) => subs.fold(0.0, (t, s) => t + (s.month == null ? s.amount : s.amount / 12));
