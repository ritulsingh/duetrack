import 'package:intl/intl.dart';

import 'sheet_table.dart';

/// One loan row read from a "loan tracker" tab in a sheet.
class ImportedLoan {
  final String name;
  final double principal;
  final double? received;
  final double? annualRate;
  final double emi;
  final int? tenure;
  final int? paid;
  final DateTime? start;
  final DateTime? nextDue;
  final double? totalPaid;
  final double? outstanding;

  /// Marked paid off (or closed) in the sheet.
  final bool paidOff;

  const ImportedLoan({
    required this.name,
    required this.principal,
    required this.emi,
    this.received,
    this.annualRate,
    this.tenure,
    this.paid,
    this.start,
    this.nextDue,
    this.totalPaid,
    this.outstanding,
    this.paidOff = false,
  });

  /// Processing fee and other deductions: loan amount minus money received.
  double? get fee => received != null && principal > received! ? principal - received! : null;
}

/// True when a tab looks like a loan tracker (loan name and EMI columns).
bool isLoanTrackTab(SheetTable t) =>
    _col(t, ['loan name']) != null && _col(t, ['emi amount', 'monthly emi', 'emi']) != null;

int? _col(SheetTable t, List<String> names) {
  for (final n in names) {
    for (final c in t.columns) {
      if (c.header.toLowerCase().contains(n)) return c.index;
    }
  }
  return null;
}

double? _num(String v) => double.tryParse((cleanNumber(v) ?? '').replaceAll('%', ''));

DateTime? _date(String v) {
  final s = v.trim();
  for (final p in ['d MMMM yyyy', 'd MMM yyyy', 'dd/MM/yyyy', 'd/M/yyyy', 'yyyy-MM-dd']) {
    try {
      return DateFormat(p, 'en_US').parseStrict(s);
    } catch (_) {}
  }
  return null;
}

/// Reads loans from a loan tracker tab: active ones, and ones marked paid
/// off or closed (kept as history). Total rows and other statuses are skipped.
List<ImportedLoan> parseLoanTrack(SheetTable t) {
  final name = _col(t, ['loan name']);
  final amount = _col(t, ['loan amount', 'principal']);
  final emi = _col(t, ['monthly emi', 'emi amount']) ?? _col(t, ['emi']);
  if (name == null || amount == null || emi == null) return const [];
  final received = _col(t, ['actual amount', 'received']);
  final rate = _col(t, ['interest']);
  final tenure = _col(t, ['tenure']);
  final paid = _col(t, ['emis paid']);
  final start = _col(t, ['start date', 'disbursement']);
  final next = _col(t, ['next emi', 'next due']);
  final totalPaid = _col(t, ['total paid']);
  final outstanding = _col(t, ['outstanding']);
  final status = _col(t, ['status']);
  String cell(SheetRow r, int? i) => i == null ? '' : r.cell(i).trim();

  final out = <ImportedLoan>[];
  for (final r in t.rows.where((r) => !r.slot)) {
    final n = cell(r, name);
    if (n.isEmpty || n.toLowerCase().startsWith('total')) continue;
    final st = cell(r, status).toLowerCase();
    final paidOff = ['paid', 'closed', 'complete', 'done', 'repaid'].any(st.contains);
    if (st.isNotEmpty && st != 'active' && !paidOff) continue;
    final p = _num(cell(r, amount));
    final e = _num(cell(r, emi));
    if (p == null || e == null || e <= 0) continue;
    out.add(
      ImportedLoan(
        name: n,
        principal: p,
        emi: e,
        received: _num(cell(r, received)),
        annualRate: _num(cell(r, rate)),
        tenure: _num(cell(r, tenure))?.round(),
        paid: _num(cell(r, paid))?.round(),
        start: _date(cell(r, start)),
        nextDue: _date(cell(r, next)),
        totalPaid: _num(cell(r, totalPaid)),
        outstanding: _num(cell(r, outstanding)),
        paidOff: paidOff,
      ),
    );
  }
  return out;
}
