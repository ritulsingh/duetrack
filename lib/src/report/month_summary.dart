import 'package:flutter/material.dart';

import '../data/models.dart';
import '../sheets/sheet_table.dart';
import '../sheets/spend_log.dart';

typedef Expense = ({String title, DateTime date, double amount, String category});

/// Everything about one month: spending, EMIs paid, what's still owed and
/// savings, for the report screen and its PDF.
class MonthSummary {
  final DateTime month;
  final double spent;
  final double prevSpent;
  final List<MapEntry<String, double>> categories; // biggest first
  final List<Expense> biggest;
  final int days; // days with spending
  final double emiPaid;
  final int emiCount;

  /// What the spending log files under an "EMI" category this month. It can
  /// differ from [emiPaid]: the log may include loans DueTrack doesn't track.
  final double sheetEmi;
  final double stillOwed;
  final double? budget;
  final double goalsSaved;
  final double goalsTarget;

  const MonthSummary({
    required this.month,
    required this.spent,
    required this.prevSpent,
    required this.categories,
    required this.biggest,
    required this.days,
    required this.emiPaid,
    required this.emiCount,
    this.sheetEmi = 0,
    required this.stillOwed,
    required this.budget,
    required this.goalsSaved,
    required this.goalsTarget,
  });

  double get perDay => spent / DateUtils.getDaysInMonth(month.year, month.month);
}

MonthSummary buildMonthSummary(Ledger ledger, SheetTable? t, DateTime month, {double? budget}) {
  bool inMonth(DateTime d, DateTime m) => d.year == m.year && d.month == m.month;
  final prev = DateTime(month.year, month.month - 1);
  var spent = 0.0, prevSpent = 0.0;
  final cats = <String, double>{};
  final expenses = <Expense>[];
  final days = <int>{};
  if (t != null) {
    final desc = descriptionColumnOf(t), tag = t.tagColumn;
    for (final r in t.rows) {
      final d = t.dateOf(r), a = t.amountOf(r);
      if (d == null || a == null) continue;
      if (inMonth(d, month)) {
        spent += a;
        days.add(d.day);
        final cat = tag == null ? '' : r.cell(tag.index).trim();
        cats[cat.isEmpty ? 'Other' : cat] = (cats[cat.isEmpty ? 'Other' : cat] ?? 0) + a;
        expenses.add((title: desc == null ? '' : r.cell(desc.index).trim(), date: d, amount: a, category: cat));
      } else if (inMonth(d, prev)) {
        prevSpent += a;
      }
    }
  }
  // A lump sum for what was paid before a loan was added isn't a month's EMI.
  final before = {
    for (final d in ledger.dues)
      if (d.title == 'Paid before DueTrack') d.id,
  };
  final paid = ledger.payments.where((p) => inMonth(p.paidOn, month) && !before.contains(p.dueId)).toList();
  final sheetEmi = cats.entries.where((e) => e.key.trim().toLowerCase() == 'emi').fold(0.0, (s, e) => s + e.value);
  return MonthSummary(
    month: month,
    spent: spent,
    prevSpent: prevSpent,
    categories: cats.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
    biggest: (expenses..sort((a, b) => b.amount.compareTo(a.amount))).take(5).toList(),
    days: days.length,
    emiPaid: paid.fold(0.0, (s, p) => s + p.amount),
    emiCount: paid.length,
    sheetEmi: sheetEmi,
    stillOwed: ledger.totalOutstanding,
    budget: budget,
    goalsSaved: ledger.goals.fold(0.0, (s, g) => s + g.saved),
    goalsTarget: ledger.goals.fold(0.0, (s, g) => s + g.target),
  );
}
