import 'package:intl/intl.dart';

import 'sheets_api.dart';

enum ColumnKind { text, number, date }

class SheetColumn {
  final int index;
  final String header;
  final ColumnKind kind;
  final bool formula;

  /// Date pattern the column already uses, so new dates look the same.
  final String? datePattern;

  /// Values that repeat a lot (categories, payment methods), most used first.
  final List<String> choices;

  /// Filled on (nearly) every row in advance, like a month column.
  final bool prefilled;

  const SheetColumn({
    required this.index,
    required this.header,
    required this.kind,
    required this.formula,
    this.datePattern,
    this.choices = const [],
    this.prefilled = false,
  });

  String get letter => columnLetter(index);
  bool get writable => !formula;

  /// A date column that holds only a month and year ("November 2026").
  bool get isMonthOnly => kind == ColumnKind.date && !(datePattern?.contains('d') ?? true);

  SheetColumn withPrefilled(bool v) => SheetColumn(
    index: index,
    header: header,
    kind: kind,
    formula: formula,
    datePattern: datePattern,
    choices: choices,
    prefilled: v,
  );
}

class SheetRow {
  /// 1-based row number in Google Sheets.
  final int number;
  final List<String> cells;

  /// A prepared row (for example a date with nothing logged yet).
  final bool slot;
  const SheetRow(this.number, this.cells, {this.slot = false});

  String cell(int i) => i < cells.length ? cells[i] : '';
}

/// A tab understood as a table: one header row, typed columns, data rows.
class SheetTable {
  final int headerRow; // 1-based
  final List<SheetColumn> columns;
  final List<SheetRow> rows;

  /// Where a new row goes: the first row after the header with no entry.
  final int nextRow;

  /// What is already in [nextRow] (pre-filled month, date, …), by column.
  final List<String> nextRowCells;

  /// Code → name, when the tab explains its codes beside the table
  /// (for example 0 = Sleep, 1 = Work).
  final Map<String, String> legend;

  /// Raw formulas row by row (empty when signed out), used to keep formula
  /// columns intact when a row is written.
  final List<List<String>> formulas;

  const SheetTable({
    required this.headerRow,
    required this.columns,
    required this.rows,
    required this.nextRow,
    this.nextRowCells = const [],
    this.legend = const {},
    this.formulas = const [],
  });

  /// The formula a formula column should hold in [row]: the one already there,
  /// or the nearest one above with its row references moved, like dragging
  /// the formula down in Google Sheets.
  String? formulaFor(SheetColumn col, int row) {
    if (!col.formula) return null;
    String at(int r) =>
        r - 1 >= 0 && r - 1 < formulas.length && col.index < formulas[r - 1].length ? formulas[r - 1][col.index] : '';
    final own = at(row);
    if (own.startsWith('=')) return own;
    for (var r = row - 1; r > headerRow; r--) {
      final f = at(r);
      if (f.startsWith('=')) return shiftFormula(f, row - r);
    }
    return null;
  }

  /// Six or more columns that take the same small set of codes, like an
  /// hour-by-hour activity log. Such tabs get a grid editor.
  List<SheetColumn> get gridColumns {
    final c = columns
        .where(
          (c) =>
              !c.formula &&
              c.kind == ColumnKind.number &&
              c.choices.isNotEmpty &&
              c.choices.every((v) => int.tryParse(v) != null),
        )
        .toList();
    return c.length >= 6 ? c : const [];
  }

  bool get isGrid => gridColumns.isNotEmpty;

  /// Every code used in the grid columns, plus any from the legend, sorted.
  List<String> get gridCodes {
    final codes = {for (final c in gridColumns) ...c.choices, ...legend.keys};
    return codes.toList()..sort((a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0));
  }

  String codeLabel(String code) => legend[code] ?? code;

  SheetColumn? get monthColumn => columns.where((c) => c.isMonthOnly).firstOrNull;

  /// The row's date from [dateColumn]; day-month-only dates use this year.
  DateTime? dateOf(SheetRow r) {
    final c = dateColumn;
    if (c == null || c.isMonthOnly) return null;
    final v = r.cell(c.index).trim();
    if (v.isEmpty) return null;
    try {
      final d = DateFormat(c.datePattern ?? 'd MMMM yyyy', 'en_US').parseStrict(v);
      return c.datePattern!.contains('y') ? d : DateTime(DateTime.now().year, d.month, d.day);
    } catch (_) {
      return null;
    }
  }

  double? amountOf(SheetRow r) {
    final c = amountColumn;
    if (c == null) return null;
    return double.tryParse(cleanNumber(r.cell(c.index))?.replaceAll('%', '') ?? '');
  }

  int get entryCount => rows.where((r) => !r.slot).length;

  List<SheetColumn> get writableColumns => columns.where((c) => c.writable).toList();

  /// The leftmost non-number column whose values are mostly unique (a month,
  /// a date, a name); otherwise the most varied text column.
  SheetColumn? get titleColumn {
    final entries = rows.where((r) => !r.slot).toList();
    if (entries.isNotEmpty) {
      for (final c in columns) {
        if (c.kind == ColumnKind.number || c.formula) continue;
        final vals = entries.map((r) => r.cell(c.index)).where((v) => v.isNotEmpty).toList();
        if (vals.length * 10 >= entries.length * 8 && vals.toSet().length * 10 >= vals.length * 8) return c;
      }
    }
    final text = columns.where((c) => c.kind == ColumnKind.text && c.choices.isEmpty).toList();
    if (text.isEmpty) return columns.isEmpty ? null : columns.first;
    text.sort((a, b) => _distinct(b).compareTo(_distinct(a)));
    return text.first;
  }

  SheetColumn? get amountColumn =>
      columns.where((c) => c.kind == ColumnKind.number && !c.formula && c.choices.isEmpty).firstOrNull;

  /// Prefer a column with a full date ("Date") over a month-only one.
  SheetColumn? get dateColumn {
    final dates = columns.where((c) => c.kind == ColumnKind.date).toList();
    return dates.where((c) => c.datePattern?.contains('d') ?? false).firstOrNull ?? dates.firstOrNull;
  }

  /// The category column: one named like "Category" if there is one, else
  /// the first column picked from a short list.
  SheetColumn? get tagColumn {
    final listed = columns.where((c) => c.kind == ColumnKind.text && c.choices.isNotEmpty).toList();
    return listed
            .where((c) => RegExp(r'categ|type|head|kind|tag', caseSensitive: false).hasMatch(c.header))
            .firstOrNull ??
        listed.where((c) => !_paymentHeader.hasMatch(c.header)).firstOrNull ??
        listed.firstOrNull;
  }

  static final _paymentHeader = RegExp(
    r'pa(id|y)|mode|method|via|account|source|card|bank|wallet|upi',
    caseSensitive: false,
  );

  /// Other columns filled from a short list (like "Paid via"), payment
  /// ones first. Shown as chips when adding an expense.
  List<SheetColumn> get choiceColumns {
    final tag = tagColumn;
    final list = columns
        .where((c) => c != tag && c.writable && !c.prefilled && c.choices.isNotEmpty && c.kind == ColumnKind.text)
        .toList();
    list.sort((a, b) => (_paymentHeader.hasMatch(b.header) ? 1 : 0) - (_paymentHeader.hasMatch(a.header) ? 1 : 0));
    return list;
  }

  int _distinct(SheetColumn c) => rows.map((r) => r.cell(c.index)).toSet().length;

  static const _datePatterns = [
    'd MMMM yyyy',
    'd MMM yyyy',
    'dd/MM/yyyy',
    'd/M/yyyy',
    'M/d/yyyy',
    'yyyy-MM-dd',
    'dd-MM-yyyy',
    'MMMM yyyy',
    'MMM yyyy',
    'dd/MM',
  ];

  static SheetTable analyze(List<List<String>> values, List<List<String>> formulas) {
    String at(List<List<String>> g, int r, int c) => r < g.length && c < g[r].length ? g[r][c].trim() : '';
    int filled(List<String> row) => row.where((c) => c.trim().isNotEmpty).length;

    // Header: the first row (in the top 10) with at least two labels.
    var h = 0;
    for (var i = 0; i < values.length && i < 10; i++) {
      if (filled(values[i]) >= 2) {
        h = i;
        break;
      }
    }
    final header = h < values.length ? values[h] : const <String>[];
    var width = 0;
    for (var c = 0; c < header.length; c++) {
      if (header[c].trim().isNotEmpty) width = c + 1;
    }

    final dataIdx = [for (var r = h + 1; r < values.length; r++) r];
    final columns = <SheetColumn>[];
    for (var c = 0; c < width; c++) {
      final label = header[c].replaceAll(RegExp(r'\s+'), ' ').trim();
      final vals = [for (final r in dataIdx) at(values, r, c)].where((v) => v.isNotEmpty).toList();
      final forms = [for (final r in dataIdx) at(formulas, r, c)].where((v) => v.isNotEmpty).toList();
      final isFormula = forms.isNotEmpty && forms.where((f) => f.startsWith('=')).length * 2 >= forms.length;

      String? pattern;
      var best = 0;
      final sample = vals.take(60).toList();
      for (final p in _datePatterns) {
        final f = DateFormat(p, 'en_US');
        var ok = 0;
        for (final v in sample) {
          try {
            f.parseStrict(v);
            ok++;
          } catch (_) {}
        }
        if (ok > best) {
          best = ok;
          pattern = p;
        }
      }
      final looksDate = sample.isNotEmpty && best * 10 >= sample.length * 6;
      final looksNumber =
          sample.isNotEmpty && sample.where((v) => cleanNumber(v) != null).length * 10 >= sample.length * 6;
      final kind = looksDate
          ? ColumnKind.date
          : looksNumber
          ? ColumnKind.number
          : sample.isNotEmpty
          ? ColumnKind.text
          // A new, empty sheet: go by the header's name.
          : RegExp(r'date|day|when', caseSensitive: false).hasMatch(label)
          ? ColumnKind.date
          : RegExp(r'\b(amount|price|cost|spent|total|rs|inr)\b|₹', caseSensitive: false).hasMatch(label)
          ? ColumnKind.number
          : ColumnKind.text;

      final counts = <String, int>{};
      for (final v in vals) {
        counts[v] = (counts[v] ?? 0) + 1;
      }
      final repeats = vals.length >= 4 && counts.length <= 15 && counts.length * 2 <= vals.length;
      final choices = repeats && kind != ColumnKind.date && !isFormula
          ? (counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!)))
          : const <String>[];

      columns.add(
        SheetColumn(
          index: c,
          header: label.isEmpty ? 'Column ${columnLetter(c)}' : label,
          kind: kind,
          formula: isFormula,
          datePattern: kind == ColumnKind.date ? (looksDate ? pattern : 'd MMMM yyyy') : null,
          choices: choices,
        ),
      );
    }

    // Many sheets are prepared in advance: a month, a date or a 0-valued
    // formula on every row. Columns filled clearly more often than the rest are
    // "pre-filled"; a row is an entry only when it has something in the
    // other columns. Rows with only pre-filled cells are empty slots.
    final writable = columns.where((c) => c.writable).map((c) => c.index).toList();
    final region = dataIdx.where((r) => filled(values[r]) > 0).toList();
    final prefilled = <int>{};
    if (region.length >= 20 && writable.length >= 2) {
      final fill = {for (final c in writable) c: region.where((r) => at(values, r, c).isNotEmpty).length};
      final sorted = fill.values.toList()..sort();
      final median = sorted[sorted.length ~/ 2];
      final margin = region.length * 0.005 < 3 ? 3 : region.length * 0.005;
      // Nearly always filled, and clearly more often than the typical column.
      for (final e in fill.entries) {
        if (e.value * 100 >= region.length * 90 && e.value >= median + margin) prefilled.add(e.key);
      }
    }
    for (var i = 0; i < columns.length; i++) {
      if (prefilled.contains(columns[i].index)) columns[i] = columns[i].withPrefilled(true);
    }
    final meaningful = writable.where((c) => !prefilled.contains(c)).toList();
    // Slots are worth showing when they carry a real date to fill in (daily logs).
    final showSlots = columns.any(
      (c) => prefilled.contains(c.index) && c.kind == ColumnKind.date && (c.datePattern?.contains('d') ?? false),
    );

    final rows = <SheetRow>[];
    int? firstGap;
    for (final r in dataIdx) {
      final cells = [for (var c = 0; c < width; c++) at(values, r, c)];
      final isEntry = meaningful.any((c) => at(values, r, c).isNotEmpty);
      final isSlot = !isEntry && prefilled.any((c) => at(values, r, c).isNotEmpty);
      if (isEntry) {
        rows.add(SheetRow(r + 1, cells));
      } else {
        firstGap ??= r + 1;
        if (isSlot && showSlots) rows.add(SheetRow(r + 1, cells, slot: true));
      }
    }
    // New rows fill the first free row after the header, so totals or notes
    // further down the tab are left alone.
    final next = firstGap ?? (values.length > h + 1 ? values.length + 1 : h + 2);
    final nextCells = next - 1 < values.length
        ? [for (var c = 0; c < width; c++) at(values, next - 1, c)]
        : const <String>[];
    return SheetTable(
      headerRow: h + 1,
      columns: columns,
      rows: rows,
      nextRow: next,
      nextRowCells: nextCells,
      legend: _findLegend(values, width, columns),
      formulas: formulas,
    );
  }

  /// Looks to the right of the table for a "code | name" list explaining the
  /// codes used in the grid columns.
  static Map<String, String> _findLegend(List<List<String>> values, int width, List<SheetColumn> columns) {
    final codes = {
      for (final c in columns)
        if (c.kind == ColumnKind.number && c.choices.isNotEmpty) ...c.choices.where((v) => int.tryParse(v) != null),
    };
    if (codes.isEmpty) return const {};
    var maxLen = 0;
    for (final r in values) {
      if (r.length > maxLen) maxLen = r.length;
    }
    Map<String, String> best = const {};
    for (var c = width; c < maxLen - 1; c++) {
      final found = <String, String>{};
      for (final r in values) {
        final code = c < r.length ? r[c].trim() : '';
        final name = c + 1 < r.length ? r[c + 1].trim() : '';
        if (codes.contains(code) && name.isNotEmpty && cleanNumber(name) == null) found[code] = name;
      }
      if (found.length > best.length) best = found;
    }
    return best.length * 2 >= codes.length ? best : const {};
  }
}

/// Moves relative row references in a formula by [by] rows (A2 → A3), leaving
/// absolute ones ($A$2, A$2) and whole-column ranges (B:B) alone.
String shiftFormula(String f, int by) {
  final out = StringBuffer();
  var inString = false;
  final re = RegExp(r'(\$?)([A-Z]{1,3})(\$?)(\d+)(?![\d(])');
  var i = 0;
  while (i < f.length) {
    if (f[i] == '"') {
      inString = !inString;
      out.write(f[i]);
      i++;
      continue;
    }
    if (!inString) {
      final m = re.matchAsPrefix(f, i);
      final prevIsWord = i > 0 && RegExp(r'[A-Za-z0-9_.]').hasMatch(f[i - 1]);
      if (m != null && !prevIsWord) {
        final absRow = m.group(3) == r'$';
        final n = int.parse(m.group(4)!);
        out.write('${m.group(1)}${m.group(2)}${m.group(3)}${absRow ? n : n + by}');
        i = m.end;
        continue;
      }
    }
    out.write(f[i]);
    i++;
  }
  return out.toString();
}

/// "₹1,523.00" → "1523.00"; null when the text is not a number.
String? cleanNumber(String v) {
  final s = v.replaceAll(RegExp(r'[₹$€£,\s]|Rs\.?|INR'), '');
  if (s.isEmpty) return null;
  final pct = s.endsWith('%');
  final core = pct ? s.substring(0, s.length - 1) : s;
  if (double.tryParse(core) == null) return null;
  // "50.00" reads better as "50" in a form; the sheet keeps its own format.
  final short = core.replaceFirst(RegExp(r'\.0+$'), '');
  return pct ? '$short%' : short;
}
