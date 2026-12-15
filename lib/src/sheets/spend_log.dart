import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sheet_cache.dart';
import 'sheet_table.dart';
import 'sheets_api.dart';
import 'sheets_store.dart';

/// A tab that works as a spending log: one row per expense, with a real date
/// and an amount (like SpendyLog).
bool isLogTable(SheetTable t) => t.amountColumn != null && t.dateColumn != null && !t.dateColumn!.isMonthOnly;

typedef LogTarget = ({String sheetId, String sheetTitle, TabInfo tab, SheetTable table});

/// Finds the spending log among the connected sheets' visible tabs. Tabs
/// named like "spend" or "expense" are tried first.
Future<LogTarget?> findSpendLog(WidgetRef ref) async {
  final sheets = await ref.read(connectedSheetsProvider.future);
  bool named(TabInfo t) => RegExp('spend|expense|kharch', caseSensitive: false).hasMatch(t.title);
  for (final s in sheets) {
    final info = await ref.read(spreadsheetInfoProvider(s.id).future);
    final tabs = [...s.visibleTabs(info.tabs)]..sort((a, b) => (named(b) ? 1 : 0) - (named(a) ? 1 : 0));
    for (final tab in tabs) {
      try {
        final table = await ref.read(sheetTableProvider((id: s.id, tab: tab.title, gid: tab.gid)).future);
        if (isLogTable(table)) return (sheetId: s.id, sheetTitle: info.title, tab: tab, table: table);
      } catch (_) {
        // Skip tabs that fail to load.
      }
    }
  }
  return null;
}

/// For people without a spending sheet: makes "DueTrack Spending" in their
/// Google Drive, connects it, and returns its name.
Future<String> createSpendLog(WidgetRef ref) async {
  final wrapped = ref.read(sheetSourceProvider);
  final src = wrapped is CachingSheetSource ? wrapped.inner : wrapped;
  if (src is! ApiSheetSource) throw const SheetsException('Sign in with Google to create a sheet.');
  final id = await src.create(
    title: 'DueTrack Spending',
    tab: 'Spending',
    header: const ['Date', 'Description', 'Category', 'Amount'],
  );
  final info = await src.info(id);
  await ref.read(connectedSheetsProvider.notifier).save(info, null);
  ref.invalidate(spendLogProvider);
  return info.title;
}

/// Whether a spending log is connected, as far as is known right now
/// (false while it is still loading).
bool hasSpendLog(WidgetRef ref) => ref.read(spendLogProvider).value != null;

/// The spending log, kept loaded for Home. Refreshes when the tab is
/// re-read after a save.
final spendLogProvider = FutureProvider<LogTarget?>((ref) async {
  final sheets = await ref.watch(connectedSheetsProvider.future);
  bool named(TabInfo t) => RegExp('spend|expense|kharch', caseSensitive: false).hasMatch(t.title);
  Object? failed;
  for (final s in sheets) {
    final info = await ref.watch(spreadsheetInfoProvider(s.id).future);
    final tabs = [...s.visibleTabs(info.tabs)]..sort((a, b) => (named(b) ? 1 : 0) - (named(a) ? 1 : 0));
    for (final tab in tabs) {
      try {
        final table = await ref.watch(sheetTableProvider((id: s.id, tab: tab.title, gid: tab.gid)).future);
        if (isLogTable(table)) return (sheetId: s.id, sheetTitle: info.title, tab: tab, table: table);
      } catch (e) {
        failed ??= e;
      }
    }
  }
  // A tab that wouldn't load may be the log: say so rather than act as if
  // there's no log at all.
  if (failed != null) throw failed;
  return null;
});

/// This month's spending from a log, with last month and the top categories.
/// [emi] is the part of [month] tagged as EMI or loan payments, which the
/// loans card already counts.
typedef MonthSpend = ({
  double month,
  double today,
  double lastMonth,
  double lastToDate,
  double emi,
  List<MapEntry<String, double>> top,
});

final _emiTag = RegExp(r'\bemi|loan', caseSensitive: false);

/// True for categories that are EMI or loan payments rather than everyday
/// spending (those are counted from the loans instead).
bool isEmiCategory(String category) => _emiTag.hasMatch(category);

MonthSpend monthSpend(SheetTable t, DateTime now) {
  final last = DateTime(now.year, now.month - 1);
  final tag = t.tagColumn;
  var month = 0.0, today = 0.0, prev = 0.0, prevToDate = 0.0, emi = 0.0;
  final byTag = <String, double>{};
  for (final r in t.rows) {
    final d = t.dateOf(r);
    final a = t.amountOf(r);
    if (d == null || a == null) continue;
    if (d.year == now.year && d.month == now.month) {
      month += a;
      if (d.day == now.day) today += a;
      final k = tag == null ? '' : r.cell(tag.index).trim();
      if (k.isNotEmpty) byTag[k] = (byTag[k] ?? 0) + a;
      if (_emiTag.hasMatch(k)) emi += a;
    } else if (d.year == last.year && d.month == last.month) {
      prev += a;
      if (d.day <= now.day) prevToDate += a;
    }
  }
  final top = byTag.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return (month: month, today: today, lastMonth: prev, lastToDate: prevToDate, emi: emi, top: top);
}

/// The column that says what an expense was ("Description", "Item", …).
SheetColumn? descriptionColumnOf(SheetTable t) {
  final text = t.columns.where((c) => c.kind == ColumnKind.text && c.choices.isEmpty && !c.formula).toList();
  return text
          .where(
            (c) => RegExp(r'desc|item|what|note|title|detail|name|particular', caseSensitive: false).hasMatch(c.header),
          )
          .firstOrNull ??
      t.titleColumn;
}

/// Past entries as (what, category), newest last, for guessing categories.
List<({String desc, String cat})> categoryHistory(SheetTable t) {
  final d = descriptionColumnOf(t), tag = t.tagColumn;
  if (d == null || tag == null) return const [];
  return [
    for (final r in t.rows)
      if (r.cell(d.index).trim().isNotEmpty && r.cell(tag.index).trim().isNotEmpty)
        (desc: r.cell(d.index), cat: r.cell(tag.index).trim()),
  ];
}

/// The last category used for a new expense, to start with next time.
class LastCategoryPref {
  static const _key = 'duetrack.lastCategory';
  static Future<String?> get() async => (await SharedPreferences.getInstance()).getString(_key);
  static Future<void> set(String v) async => (await SharedPreferences.getInstance()).setString(_key, v);

  /// Last value picked in another list column ("Paid via" → "UPI").
  static Future<String?> getFor(String header) async =>
      (await SharedPreferences.getInstance()).getString('duetrack.last.${header.toLowerCase()}');
  static Future<void> setFor(String header, String v) async =>
      (await SharedPreferences.getInstance()).setString('duetrack.last.${header.toLowerCase()}', v);
}

/// The choice in [choices] that matches a bank SMS sender ("HDFCBK" → "HDFC
/// Card"), or a UPI/card choice when the SMS says so.
String? choiceForSms(List<String> choices, String sender, String body) {
  final bank = RegExp(
    r'hdfc|icici|sbi|axis|kotak|pnb|yes|idfc|indus|bob|canara|union|amex|onecard|slice|uni|jupiter|fi',
  ).firstMatch(sender.toLowerCase())?.group(0);
  final lowerBody = body.toLowerCase();
  final isUpi = lowerBody.contains('upi') || lowerBody.contains('vpa');
  final isCard = RegExp(r'\bcard\b').hasMatch(lowerBody);
  bool has(String c, String w) => c.toLowerCase().contains(w);
  if (bank != null) {
    final both = choices
        .where(
          (c) =>
              has(c, bank) &&
              (isCard
                  ? has(c, 'card')
                  : isUpi
                  ? has(c, 'upi')
                  : true),
        )
        .firstOrNull;
    if (both != null) return both;
    final byBank = choices.where((c) => has(c, bank)).firstOrNull;
    if (byBank != null) return byBank;
  }
  if (isUpi) return choices.where((c) => has(c, 'upi')).firstOrNull;
  if (isCard) return choices.where((c) => has(c, 'card')).firstOrNull;
  return null;
}

/// [cells] plus the row's formulas, the way a fill-down would write them,
/// so totals keep working.
Map<int, String> withFormulas(SheetTable t, int row, Map<int, String> cells) => {
  ...cells,
  for (final col in t.columns.where((c) => c.formula)) col.index: ?t.formulaFor(col, row),
};

/// Writes [cells] into [row] and puts the row's formulas back.
Future<void> writeRow(WidgetRef ref, String sheetId, TabInfo tab, SheetTable t, int row, Map<int, String> cells) async {
  await ref.read(sheetSourceProvider).writeCells(sheetId, tab, row, withFormulas(t, row, cells));
  ref.invalidate(sheetTableProvider((id: sheetId, tab: tab.title, gid: tab.gid)));
}

String formatSheetDate(SheetColumn col, DateTime d) {
  final s = DateFormat(col.datePattern ?? 'd MMMM yyyy', 'en_US').format(d);
  return col.isMonthOnly ? ' $s' : s; // matches the " November 2026" style
}

/// Adds one expense to the spending log: amount, description, category and
/// date (plus the month column, if the sheet has one).
Future<({int row, List<int> columns})> addExpense(
  WidgetRef ref,
  LogTarget target, {
  required double amount,
  required String description,
  String? category,
  DateTime? date,
  Map<int, String> extra = const {},
}) async {
  // Re-read the tab so the next free row is current (never overwrite).
  final key = (id: target.sheetId, tab: target.tab.title, gid: target.tab.gid);
  final t = await freshTable(ref, key);
  final d = date ?? DateTime.now();
  final cells = <int, String>{};
  cells[t.amountColumn!.index] = amount == amount.roundToDouble()
      ? amount.round().toString()
      : amount.toStringAsFixed(2);
  cells[t.dateColumn!.index] = formatSheetDate(t.dateColumn!, d);
  final month = t.monthColumn;
  if (month != null && month.writable) cells[month.index] = formatSheetDate(month, d);
  final title = descriptionColumnOf(t);
  if (title != null && title.writable && !cells.containsKey(title.index) && description.isNotEmpty) {
    cells[title.index] = description;
  }
  final tag = t.tagColumn;
  if (tag != null && category != null) {
    // Reuse the sheet's own spelling, e.g. "EMI" rather than "emi".
    final match = tag.choices.where((c) => c.toLowerCase() == category.toLowerCase()).firstOrNull;
    cells[tag.index] = match ?? category;
  }
  // Other list columns the user picked (like "Paid via").
  for (final e in extra.entries) {
    if (e.value.isNotEmpty && !cells.containsKey(e.key)) cells[e.key] = e.value;
  }
  // Don't rewrite cells the prepared row already has (like the month).
  final prepared = t.nextRowCells;
  cells.removeWhere((i, v) => i < prepared.length && prepared[i] == v);
  await writeRow(ref, target.sheetId, target.tab, t, t.nextRow, cells);
  return (row: t.nextRow, columns: cells.keys.toList());
}

/// Empties cells written by [addExpense] (used by Undo). Formulas stay.
/// Takes the app's container so it still works after the screen that added
/// the expense has closed.
Future<void> clearCells(ProviderContainer c, LogTarget target, int row, List<int> columns) async {
  final key = (id: target.sheetId, tab: target.tab.title, gid: target.tab.gid);
  final src = c.read(sheetSourceProvider);
  if (src is CachingSheetSource) await src.ensureFresh(target.sheetId, target.tab);
  c.invalidate(sheetTableProvider(key));
  final t = await c.read(sheetTableProvider(key).future);
  await src.writeCells(target.sheetId, target.tab, row, withFormulas(t, row, {for (final col in columns) col: ''}));
  c.invalidate(sheetTableProvider(key));
}

/// Whether EMI payments should also be added to the spending log.
class EmiLogPref {
  static const _key = 'duetrack.logEmiToSheet';
  static Future<bool> get() async => (await SharedPreferences.getInstance()).getBool(_key) ?? true;
  static Future<void> set(bool v) async => (await SharedPreferences.getInstance()).setBool(_key, v);
}
