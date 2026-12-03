import 'package:duetrack/src/data/models.dart';
import 'package:duetrack/src/notifications/reminder_plan.dart';
import 'package:duetrack/src/notifications/reminder_prefs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 30, 16, 0);
  final loan = Account(id: 'a', type: AccountType.loan, name: 'HDFC Personal Loan', createdAt: now);
  Due due(String id, DateTime d, double amt, {double? min}) =>
      Due(id: id, accountId: 'a', title: 'EMI $id', dueDate: d, amount: amt, minimumDue: min);

  test('early reminder and due-day reminder at the chosen time', () {
    final l = Ledger(accounts: [loan], dues: [due('4', DateTime(2026, 12, 5), 10800)]);
    final plan = planDueReminders(l, const ReminderPrefs(daysBefore: 1, dueMinutes: 9 * 60), now);
    expect(plan.map((r) => r.at), [DateTime(2026, 12, 4, 9), DateTime(2026, 12, 5, 9)]);
    expect(plan.first.title, '₹10,800 due tomorrow');
    expect(plan.first.body, contains('HDFC Personal Loan'));
    expect(plan.last.title, '₹10,800 due today');
    expect(plan.last.payload, '/due/4');
  });

  test('on-the-day only, paid dues skipped, past times skipped', () {
    final l = Ledger(
      accounts: [loan],
      dues: [
        due('a', DateTime(2026, 12, 1), 500),
        due('b', DateTime(2026, 12, 2), 700),
        due('c', DateTime(2026, 11, 30), 100),
      ],
      payments: [Payment(id: 'p', dueId: 'b', accountId: 'a', amount: 700, paidOn: now)],
    );
    final plan = planDueReminders(l, const ReminderPrefs(daysBefore: 0, dueMinutes: 9 * 60), now);
    // 'a' on its day; 'b' is paid; 'c' is due today but 9:00 has passed.
    expect(plan.map((r) => r.payload), ['/due/a']);
  });

  test('overdue dues get one summary reminder at the next reminder time', () {
    final l = Ledger(
      accounts: [loan],
      dues: [due('x', DateTime(2026, 11, 20), 300), due('y', DateTime(2026, 11, 25), 200)],
    );
    final plan = planDueReminders(l, const ReminderPrefs(dueMinutes: 9 * 60), now);
    expect(plan.single.title, '2 payments are overdue');
    expect(plan.single.body, startsWith('₹500'));
    expect(plan.single.at, DateTime(2026, 12, 1, 9));
  });

  test('partly paid dues remind for what is left, with the minimum due', () {
    final l = Ledger(
      accounts: [loan],
      dues: [due('c', DateTime(2026, 12, 10), 5000, min: 250)],
      payments: [Payment(id: 'p', dueId: 'c', accountId: 'a', amount: 1000, paidOn: now)],
    );
    final plan = planDueReminders(l, const ReminderPrefs(daysBefore: 3), now);
    expect(plan.first.title, '₹4,000 due in 3 days');
    expect(plan.first.body, contains('minimum ₹250'));
  });

  test('turned off, and capped for the iOS 64-notification limit', () {
    final many = [for (var i = 0; i < 40; i++) due('$i', DateTime(2026, 12, 1).add(Duration(days: i)), 100)];
    final l = Ledger(accounts: [loan], dues: many);
    expect(planDueReminders(l, const ReminderPrefs(dues: false), now), isEmpty);
    expect(planDueReminders(l, const ReminderPrefs(), now).length, maxScheduled);
  });
}
