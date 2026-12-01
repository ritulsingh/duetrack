import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// Writes [cells] into [row] and puts the row's formulas back, the same way
/// a fill-down would, so totals keep working.
Future<void> writeRow(WidgetRef ref, String sheetId, TabInfo tab, SheetTable t, int row, Map<int, String> cells) async {
  final all = {...cells};
  for (final col in t.columns.where((c) => c.formula)) {
    final f = t.formulaFor(col, row);
    if (f != null) all[col.index] = f;
  }
  await ref.read(sheetSourceProvider).writeCells(sheetId, tab, row, all);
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
}) async {
  // Re-read the tab so the next free row is current (never overwrite).
  final key = (id: target.sheetId, tab: target.tab.title, gid: target.tab.gid);
  ref.invalidate(sheetTableProvider(key));
  final t = await ref.read(sheetTableProvider(key).future);
  final d = date ?? DateTime.now();
  final cells = <int, String>{};
  cells[t.amountColumn!.index] = amount == amount.roundToDouble() ? amount.round().toString() : amount.toStringAsFixed(2);
  cells[t.dateColumn!.index] = formatSheetDate(t.dateColumn!, d);
  final month = t.monthColumn;
  if (month != null && month.writable) cells[month.index] = formatSheetDate(month, d);
  final title = t.titleColumn;
  if (title != null && title.writable && !cells.containsKey(title.index)) cells[title.index] = description;
  final tag = t.tagColumn;
  if (tag != null && category != null) {
    // Reuse the sheet's own spelling, e.g. "EMI" rather than "emi".
    final match = tag.choices.where((c) => c.toLowerCase() == category.toLowerCase()).firstOrNull;
    cells[tag.index] = match ?? category;
  }
  // Don't rewrite cells the prepared row already has (like the month).
  final prepared = t.nextRowCells;
  cells.removeWhere((i, v) => i < prepared.length && prepared[i] == v);
  await writeRow(ref, target.sheetId, target.tab, t, t.nextRow, cells);
  return (row: t.nextRow, columns: cells.keys.toList());
}

/// Empties cells written by [addExpense] (used by Undo). Formulas stay.
Future<void> clearCells(WidgetRef ref, LogTarget target, int row, List<int> columns) async {
  final fresh = await ref.read(sheetTableProvider((id: target.sheetId, tab: target.tab.title, gid: target.tab.gid)).future);
  await writeRow(ref, target.sheetId, target.tab, fresh, row, {for (final c in columns) c: ''});
}

/// Whether EMI payments should also be added to the spending log.
class EmiLogPref {
  static const _key = 'duetrack.logEmiToSheet';
  static Future<bool> get() async => (await SharedPreferences.getInstance()).getBool(_key) ?? true;
  static Future<void> set(bool v) async => (await SharedPreferences.getInstance()).setBool(_key, v);
}
