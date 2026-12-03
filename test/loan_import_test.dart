import 'dart:io';

import 'package:duetrack/src/data/store.dart';
import 'package:duetrack/src/sheets/loan_import.dart';
import 'package:duetrack/src/sheets/sheet_table.dart';
import 'package:duetrack/src/sheets/sheets_api.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Uses a CSV export of a real Loan Track tab when present (local dev only).
const _file =
    '/private/tmp/claude-501/-Users-ritulsingh-Developer-flutter-projects-duefarme/9a47d0c9-6432-41c3-9e16-6a1adc597d1f/scratchpad/sheet/loan_track.csv';

void main() {
  test('imports active loans with the right schedule', () async {
    final f = File(_file);
    if (!f.existsSync()) return;
    final table = SheetTable.analyze(parseCsv(f.readAsStringSync()), const []);
    expect(isLoanTrackTab(table), isTrue);
    final all = parseLoanTrack(table);
    final loans = all.where((l) => !l.paidOff).toList();
    expect(loans.map((l) => l.name), [
      'SBI Edu Loan',
      'Navi Loan',
      'Zype',
      'Ring',
      'Slice',
      'whizdm (Cred)',
      'Chinmay',
    ]);
    expect(all.where((l) => l.paidOff), hasLength(19));

    SharedPreferences.setMockInitialValues({});
    final c = ProviderContainer();
    addTearDown(c.dispose);
    await c.read(ledgerProvider.future);
    final store = c.read(ledgerProvider.notifier);
    final now = DateTime(2026, 12, 1, 12);
    for (final l in loans) {
      expect(await store.importLoan(l, now: now), isTrue);
    }
    expect(await store.importLoan(loans.first, now: now), isFalse); // no duplicates
    final done = all.where((l) => l.paidOff).toList();
    for (final l in done) {
      expect(await store.importLoan(l, now: now), isTrue, reason: '${l.name} ${l.start}');
    }
    for (final l in done) {
      expect(await store.importLoan(l, now: now), isFalse); // second import adds nothing
    }

    final ledger = c.read(ledgerProvider).requireValue;
    String sum(String name) {
      final a = ledger.accounts.firstWhere((a) => a.name == name);
      final dues = ledger.duesFor(a.id);
      final paid = dues.where(ledger.isPaid).length;
      final next = dues.firstWhere((d) => !ledger.isPaid(d));
      return '$paid/${dues.length} next ${next.dueDate.day}/${next.dueDate.month} left ${ledger.outstandingFor(a.id).round()}';
    }

    expect(sum('Navi Loan'), '3/23 next 4/12 left 177000');
    expect(sum('Zype'), '2/9 next 8/12 left 26761');
    expect(sum('Ring'), '2/24 next 4/12 left 135938');
    expect(sum('Slice'), '2/9 next 10/12 left 27458');
    expect(sum('whizdm (Cred)'), '1/6 next 3/12 left 22820');
    // SBI: earlier payments kept as one record, ₹3,53,000 left from 9 Dec.
    expect(sum('SBI Edu Loan'), '1/25 next 9/12 left 353000');
    final sbi = ledger.duesFor(ledger.accounts.first.id);
    expect(sbi.last.amount, 8000);
    expect(ledger.accounts.firstWhere((a) => a.name == 'Navi Loan').processingFee, 7500);

    // Paid-off loans: fully paid, nothing due, never dated after today.
    final closed = ledger.accounts.where((a) => a.name.contains(' · ')).toList();
    expect(closed, hasLength(19));
    for (final a in closed) {
      expect(ledger.outstandingFor(a.id), lessThan(.5), reason: a.name);
      expect(ledger.duesFor(a.id).every((d) => !d.dueDate.isAfter(now)), isTrue, reason: a.name);
    }
    final payRupik = closed.firstWhere((a) => a.name == 'PayRupik · 29 Sep 2026');
    final dues = ledger.duesFor(payRupik.id);
    expect(dues.map((d) => '${d.dueDate.day}/${d.dueDate.month} ${d.amount}'), [
      '28/9 16885.0',
      '28/10 16885.0',
      '28/11 16885.0',
    ]);
  });
}
