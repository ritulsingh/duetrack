import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sheet_table.dart';
import 'spend_log.dart';

/// Days you said you spent nothing, so they still count towards the streak.
/// Stored as "yyyy-MM-dd". Also written by the notification's "Nothing
/// today" button, which can run while the app is closed.
const noSpendKey = 'duetrack.noSpendDays';

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Marks [day] as a day with nothing spent, straight in storage.
Future<void> saveNoSpendDay(DateTime day) async {
  final p = await SharedPreferences.getInstance();
  await p.reload(); // may have changed in another isolate
  final days = {...?p.getStringList(noSpendKey), dayKey(day)}.toList()..sort();
  // Only the last year matters for the streak.
  await p.setStringList(noSpendKey, days.length > 400 ? days.sublist(days.length - 400) : days);
}

final noSpendDaysProvider = NotifierProvider<NoSpendDays, Set<String>>(NoSpendDays.new);

class NoSpendDays extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    reload();
    return const {};
  }

  Future<void> reload() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    state = {...?p.getStringList(noSpendKey)};
  }

  Future<void> markToday() async {
    await saveNoSpendDay(DateTime.now());
    await reload();
  }
}

/// The days that have at least one expense in the log.
Set<String> loggedDays(SheetTable t) => {
  for (final r in t.rows)
    if (t.dateOf(r) case final d? when t.amountOf(r) != null) dayKey(d),
};

/// How many days in a row you've logged something (or said "nothing
/// today"). Today counts once it's logged; if it isn't yet, the streak up to
/// yesterday is still alive.
int logStreak(Set<String> logged, Set<String> noSpend, DateTime now) {
  bool done(DateTime d) => logged.contains(dayKey(d)) || noSpend.contains(dayKey(d));
  var day = DateTime(now.year, now.month, now.day);
  if (!done(day)) day = DateTime(day.year, day.month, day.day - 1);
  var n = 0;
  while (done(day) && n < 1000) {
    n++;
    day = DateTime(day.year, day.month, day.day - 1);
  }
  return n;
}

/// Something you buy often: what, how much it usually costs, which category.
typedef UsualItem = ({String desc, double amount, String? category, int times});

/// The things you add most in the last [days] days (at least twice), most
/// frequent first, using the latest price for each.
List<UsualItem> usualItems(SheetTable t, DateTime now, {int days = 60, int max = 8}) {
  final descCol = whatColumn(t);
  if (descCol == null) return const [];
  final tag = t.tagColumn;
  final from = DateTime(now.year, now.month, now.day - days);
  final byKey = <String, ({String desc, double amount, String? category, int times, DateTime last})>{};
  for (final r in t.rows) {
    final d = t.dateOf(r), a = t.amountOf(r);
    final desc = r.cell(descCol.index).trim();
    if (d == null || a == null || a <= 0 || desc.isEmpty || d.isBefore(from)) continue;
    final key = desc.toLowerCase();
    final cat = tag == null ? null : r.cell(tag.index).trim();
    final old = byKey[key];
    final newer = old == null || !d.isBefore(old.last);
    byKey[key] = (
      desc: newer ? desc : old.desc,
      amount: newer ? a : old.amount,
      category: newer && cat != null && cat.isNotEmpty ? cat : old?.category,
      times: (old?.times ?? 0) + 1,
      last: newer ? d : old.last,
    );
  }
  final list = byKey.values.where((v) => v.times >= 2).toList()
    ..sort((a, b) => b.times != a.times ? b.times.compareTo(a.times) : b.last.compareTo(a.last));
  return [for (final v in list.take(max)) (desc: v.desc, amount: v.amount, category: v.category, times: v.times)];
}

/// Today's expenses in the log, as (what, amount).
List<({String desc, double amount, String category})> todaysEntries(SheetTable t, DateTime now) {
  final descCol = whatColumn(t);
  final tag = t.tagColumn;
  final today = dayKey(now);
  return [
    for (final r in t.rows)
      if (t.dateOf(r) case final d? when dayKey(d) == today && t.amountOf(r) != null)
        (
          desc: descCol == null ? '' : r.cell(descCol.index).trim(),
          amount: t.amountOf(r)!,
          category: tag == null ? '' : r.cell(tag.index).trim(),
        ),
  ];
}

/// The column saying what each expense was. A "Description" column with
/// few different values can look like a list column, so the header decides
/// first.
SheetColumn? whatColumn(SheetTable t) {
  final skip = {t.dateColumn?.index, t.amountColumn?.index, t.tagColumn?.index};
  return t.columns
          .where(
            (c) =>
                !skip.contains(c.index) &&
                RegExp(r'desc|item|what|note|detail|particular', caseSensitive: false).hasMatch(c.header),
          )
          .firstOrNull ??
      descriptionColumnOf(t);
}
