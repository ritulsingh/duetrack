import 'package:duetrack/src/data/models.dart';
import 'package:duetrack/src/diary/diary.dart';
import 'package:duetrack/src/sheets/cashflow.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

SpendEntry e(DateTime d, String cat, double amount) => (date: d, what: cat, category: cat, amount: amount);

void main() {
  test('salary and money received round-trip for cloud sync', () async {
    SharedPreferences.setMockInitialValues({});
    expect(CashflowStore.hasData(await CashflowStore.read()), isFalse);
    final data = {
      'salary': {'amount': 90000.0, 'payday': 25},
      'received': [
        {'id': '1', 'amount': 5000, 'from': 'Mom', 'date': '2026-12-05T00:00:00.000'},
      ],
    };
    await CashflowStore.write(data, 42);
    final back = await CashflowStore.read();
    expect(back['salary'], {'amount': 90000.0, 'payday': 25});
    expect((back['received'] as List).single['from'], 'Mom');
    expect(await CashflowStore.stamp(), 42);

    int? pushed;
    CashflowStore.onLocalChange = (_, s) => pushed = s;
    await CashflowStore.changed();
    CashflowStore.onLocalChange = null;
    expect(pushed, greaterThan(42));
  });

  test('pay cycle runs from the last payday to the next', () {
    expect(payCycle(1, DateTime(2026, 12, 14)), (start: DateTime(2026, 12, 1), end: DateTime(2027, 1, 1)));
    // Before this month's payday: the cycle started last month.
    expect(payCycle(25, DateTime(2026, 12, 14)), (start: DateTime(2026, 11, 25), end: DateTime(2026, 12, 25)));
    // On payday a new cycle starts.
    expect(payCycle(14, DateTime(2026, 12, 14, 9)), (start: DateTime(2026, 12, 14), end: DateTime(2027, 1, 14)));
    // Payday 31 in a short month falls on its last day.
    expect(payCycle(31, DateTime(2027, 2, 10)), (start: DateTime(2027, 1, 31), end: DateTime(2027, 2, 28)));
  });

  test('cash flow takes EMIs from the loans and everyday spending from the sheet', () {
    final ledger = Ledger(
      accounts: [Account(id: 'a', type: AccountType.loan, name: 'SBI', createdAt: DateTime(2026))],
      dues: [
        Due(id: 'late', accountId: 'a', title: 'EMI 1', dueDate: DateTime(2026, 11, 20), amount: 5000), // unpaid
        Due(id: 'd1', accountId: 'a', title: 'EMI 2', dueDate: DateTime(2026, 12, 3), amount: 10000), // paid
        Due(id: 'd2', accountId: 'a', title: 'EMI 3', dueDate: DateTime(2026, 12, 20), amount: 8000),
        Due(id: 'next', accountId: 'a', title: 'EMI 4', dueDate: DateTime(2027, 1, 3), amount: 9000), // next cycle
        Due(id: 'old', accountId: 'a', title: 'Paid before DueTrack', dueDate: DateTime(2026, 12, 2), amount: 50000),
      ],
      payments: [Payment(id: 'p', dueId: 'd1', accountId: 'a', amount: 10000, paidOn: DateTime(2026, 12, 3))],
    );
    final spends = [
      e(DateTime(2026, 11, 30), 'Food', 999), // last cycle
      e(DateTime(2026, 12, 2), 'Food', 1500),
      e(DateTime(2026, 12, 3), 'EMI', 10000), // counted from the loan, not twice
      e(DateTime(2026, 12, 10), 'Rent', 12000),
      e(DateTime(2026, 12, 20), 'Food', 400), // future, ignored
    ];
    final f = cashFlow((amount: 60000, payday: 1), ledger, spends, DateTime(2026, 12, 14));
    expect(f.emis, 5000 + 10000 + 8000);
    expect(f.emisLeft, 5000 + 8000);
    expect(f.spent, 13500);
    expect(f.free, 60000 - 23000 - 13500);
    expect(f.daysLeft, 18);

    // Cash from family adds to what's left; only this cycle, up to today.
    final g = cashFlow(
      (amount: 60000, payday: 1),
      ledger,
      spends,
      DateTime(2026, 12, 14),
      received: [
        (id: '1', amount: 3000, from: 'Mom', date: DateTime(2026, 11, 28)), // last cycle
        (id: '2', amount: 5000, from: 'Mom', date: DateTime(2026, 12, 5)),
        (id: '3', amount: 2000, from: 'Sister', date: DateTime(2026, 12, 14, 18)),
        (id: '4', amount: 9000, from: 'Mom', date: DateTime(2026, 12, 15)), // future
      ],
    );
    expect(g.received, 7000);
    expect(g.free, f.free + 7000);

    // Safe to spend: this morning's free money split over the 18 days left.
    final h = cashFlow(
      (amount: 60000, payday: 1),
      ledger,
      [...spends, e(DateTime(2026, 12, 14, 13), 'Food', 600)],
      DateTime(2026, 12, 14, 20),
    );
    final s = safeToday(h);
    expect(h.spentToday, 600);
    expect(s.days, 18);
    expect(s.daily, closeTo((h.free + 600) / 18, .01));
    expect(s.left, closeTo(s.daily - 600, .01));
    // Tomorrow gets the rest split over 17 days; after payday, nothing.
    expect(safeOn(h, DateTime(2026, 12, 15), DateTime(2026, 12, 14, 20)), closeTo(h.free / 17, .01));
    expect(safeOn(h, DateTime(2027, 1, 2), DateTime(2026, 12, 14, 20)), 0);
  });
}
