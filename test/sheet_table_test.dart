import 'package:duetrack/src/sheets/spend_log.dart';
import 'dart:io';

import 'package:duetrack/src/sheets/sheet_table.dart';
import 'package:duetrack/src/sheets/sheets_api.dart';
import 'package:flutter_test/flutter_test.dart';

// Uses CSV exports of a real sheet when present (local dev only).
const _dir =
    '/private/tmp/claude-501/-Users-ritulsingh--claude-spares-spare-gQOOWT/9a47d0c9-6432-41c3-9e16-6a1adc597d1f/scratchpad/sheet';

void main() {
  test('link parsing', () {
    expect(
      spreadsheetIdFrom(
        'https://docs.google.com/spreadsheets/d/1ClDBrKa1jOFau47BfdqXwStkSJ9HjiyYTk1q0e_9STM/edit?gid=1#gid=1',
      ),
      '1ClDBrKa1jOFau47BfdqXwStkSJ9HjiyYTk1q0e_9STM',
    );
    expect(spreadsheetIdFrom('hello'), isNull);
    expect(columnLetter(0), 'A');
    expect(columnLetter(25), 'Z');
    expect(columnLetter(26), 'AA');
  });

  test('formulas move down like a fill-down', () {
    expect(shiftFormula('=SUMIF(B:B, B1543, E:E)', 1), '=SUMIF(B:B, B1544, E:E)');
    expect(shiftFormula(r'=A2*$B$1+C$3-SUM(D2:D9)', 2), r'=A4*$B$1+C$3-SUM(D4:D11)');
    expect(shiftFormula('=IF(A2="B2","x",LOG10(A2))', 1), '=IF(A3="B2","x",LOG10(A3))');
  });

  test('csv parser handles quotes and newlines', () {
    expect(parseCsv('a,"b, c","d\n""e"""\n1,2,3'), [
      ['a', 'b, c', 'd\n"e"'],
      ['1', '2', '3'],
    ]);
  });

  test('analyzes a spending log', () {
    final f = File('$_dir/SpendyLog.csv');
    if (!f.existsSync()) return;
    final values = parseCsv(f.readAsStringSync());
    // Column G holds =SUMIF(...) in the real sheet.
    final formulas = [
      for (final r in values) [for (var c = 0; c < r.length; c++) c == 6 ? '=SUMIF(B:B,B2,E:E)' : r[c]],
    ];
    final t = SheetTable.analyze(values, formulas);
    expect(t.columns.length, 7);
    expect(t.columns[6].formula, isTrue);
    expect(t.columns[1].kind, ColumnKind.date);
    expect(t.columns[4].kind, ColumnKind.number);
    expect(t.columns[2].choices, contains('Food'));
    expect(t.nextRow, 1544); // first empty prepared row, not after the totals row at the bottom
    expect(t.rows.where((r) => r.cell(3).isEmpty && r.cell(4).isEmpty), isEmpty);
    expect(t.dateColumn?.header, 'Date');
    expect(t.isGrid, isFalse);
    expect(t.columns[0].prefilled, isTrue); // Month
    expect(t.amountOf(t.rows.lastWhere((r) => r.cell(3) == 'EatClub')), 333);
    expect(t.nextRowCells.first.trim(), 'November 2026'); // prepared month is reused

    // Signed out there is no formula info; the 0-valued total still must not
    // turn prepared rows into entries.
    final pub = SheetTable.analyze(values, const []);
    expect(pub.nextRow, 1544);
    expect(pub.rows.where((r) => r.cell(3).isEmpty && r.cell(4).isEmpty && !r.cell(1).contains('Total')), isEmpty);
  });

  test('analyzes an hourly daily log', () {
    final f = File('$_dir/Daily_Logging.csv');
    if (!f.existsSync()) return;
    final t = SheetTable.analyze(parseCsv(f.readAsStringSync()), const []);
    expect(t.columns.length, 26);
    expect(t.columns[2].header, '12:00 am');
    // Days with nothing logged are slots to fill in, and Add goes to the first one.
    final firstSlot = t.rows.firstWhere((r) => r.slot);
    expect(t.nextRow, firstSlot.number);
    expect(t.nextRowCells.first, firstSlot.cell(0));
    // 24 hour columns become a grid, and the code legend beside the table is found.
    expect(t.gridColumns.length, 24);
    expect(t.codeLabel('0'), 'Sleep');
    expect(t.codeLabel('1'), 'Work');
    expect(t.dateOf(t.rows.first), isNotNull);
  });

  test('a brand-new sheet with only headers works as a spending log', () {
    final t = SheetTable.analyze([
      ['Date', 'Description', 'Category', 'Amount'],
    ], const []);
    expect(t.dateColumn?.header, 'Date');
    expect(t.amountColumn?.header, 'Amount');
    expect(t.nextRow, 2);
    expect(isLogTable(t), isTrue);
  });
}
