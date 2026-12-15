import 'package:duetrack/src/data/models.dart';
import 'package:duetrack/src/diary/diary.dart';
import 'package:duetrack/src/notifications/reminder_prefs.dart';
import 'package:duetrack/src/ui/screens/ask_screen.dart';
import 'package:flutter_test/flutter_test.dart';

Workout w(String id, String day, DateTime date, List<GymSet> sets, {bool done = true}) =>
    Workout(id: id, day: day, date: date, sets: sets, finishedAt: done ? date : null);

GymSet s(String ex, double kg, int reps) => GymSet(exercise: ex, kg: kg, reps: reps);

SpendEntry e(DateTime d, String what, String cat, double amount) =>
    (date: d, what: what, category: cat, amount: amount);

void main() {
  final now = DateTime(2026, 12, 8, 7, 30); // Tuesday morning
  final sbi = Account(id: 'sbi', type: AccountType.loan, name: 'SBI Edu Loan', createdAt: DateTime(2026), emi: 7134);
  final card = Account(id: 'card', type: AccountType.creditCard, name: 'Slice', createdAt: DateTime(2026));
  final ledger = Ledger(
    accounts: [sbi, card],
    dues: [
      Due(id: 'd1', accountId: 'sbi', title: 'EMI 1', dueDate: DateTime(2026, 11, 9), amount: 7134),
      Due(id: 'd2', accountId: 'sbi', title: 'EMI 2', dueDate: DateTime(2026, 12, 9), amount: 7134),
      Due(id: 'old', accountId: 'card', title: 'Paid before DueTrack', dueDate: DateTime(2026, 1, 1), amount: 5000),
      Due(id: 'c1', accountId: 'card', title: 'Bill', dueDate: DateTime(2026, 3, 10), amount: 3923),
    ],
    payments: [
      Payment(id: 'p1', dueId: 'd1', accountId: 'sbi', amount: 7134, paidOn: DateTime(2026, 11, 9)),
      Payment(id: 'p0', dueId: 'old', accountId: 'card', amount: 5000, paidOn: DateTime(2026, 11, 9)),
      Payment(id: 'p2', dueId: 'c1', accountId: 'card', amount: 3923, paidOn: DateTime(2026, 3, 10)),
    ],
    workouts: [
      w('a', 'push', DateTime(2026, 12, 7, 18), [s('Incline DB Press', 20, 10), s('Incline DB Press', 22.5, 8)]),
      w('b', 'pull', DateTime(2026, 12, 8, 6), [], done: false), // opened, empty
    ],
    body: [
      BodyEntry(id: 'b1', date: DateTime(2026, 11, 20), weight: 74),
      BodyEntry(id: 'b2', date: DateTime(2026, 11, 30), weight: 72.5),
    ],
  );
  final spends = [
    e(DateTime(2026, 11, 9), 'SBI EMI', 'EMI', 7134), // same as the payment: shown once
    e(DateTime(2026, 11, 15), 'Swiggy', 'Food', 450),
    e(DateTime(2026, 12, 7), 'Swiggy', 'Food', 300),
    e(DateTime(2026, 12, 7), 'Rent', 'Rent', 12000),
  ];

  test('timeline puts each day together, newest first, without doubling EMIs', () {
    final days = timeline(ledger, spends, from: DateTime(2026, 11, 1), to: now);
    expect(days.map((d) => d.date), [
      DateTime(2026, 12, 7),
      DateTime(2026, 11, 30),
      DateTime(2026, 11, 20),
      DateTime(2026, 11, 15),
      DateTime(2026, 11, 9),
    ]);
    final dec7 = days.first;
    expect(dec7.events.map((e) => e.kind), [DayEventKind.spend, DayEventKind.spend, DayEventKind.workout]);
    expect(dec7.spent, 12300);
    expect(dec7.events.last.route, '/gym/workout/a');
    final nov9 = days.last;
    expect(nov9.events.single.kind, DayEventKind.payment); // sheet row folded in, "paid before" left out
    expect(nov9.events.single.title, 'Paid SBI Edu Loan');
    expect(nov9.spent, 7134);
  });

  test('the morning briefing says what is due, the workout, money and body', () {
    final lines = morningBriefing(ledger, spends, now: now, budget: 20000);
    expect(lines.first.kind, BriefKind.due);
    expect(lines.first.text, contains('SBI Edu Loan'));
    expect(lines.first.text, contains('due tomorrow'));
    expect(lines.any((l) => l.kind == BriefKind.gym && l.text.contains('Pull')), isTrue);
    final money = lines.firstWhere((l) => l.kind == BriefKind.money);
    expect(money.text, contains('₹12,300 yesterday'));
    expect(money.text, contains('62%'));

    // An EMI paid yesterday is not everyday spending.
    final withEmi = [...spends, e(DateTime(2026, 12, 7), 'Navi EMI', 'EMI', 7311)];
    final m2 = morningBriefing(ledger, withEmi, now: now).firstWhere((l) => l.kind == BriefKind.money);
    expect(m2.text, contains('₹12,300 yesterday'));
    expect(lines.any((l) => l.kind == BriefKind.body), isTrue); // last weigh-in 8 days ago

    final rest = morningBriefing(ledger, null, now: now, restDay: DateTime.tuesday);
    expect(rest.any((l) => l.kind == BriefKind.money), isFalse);
    expect(rest.firstWhere((l) => l.kind == BriefKind.gym).text, startsWith('Rest day'));
  });

  test('overdue payments come first and are marked urgent', () {
    final late = morningBriefing(ledger, null, now: DateTime(2026, 12, 12, 8));
    expect(late.first.urgent, isTrue);
    expect(late.first.text, contains('overdue'));
    expect(late.first.route, '/due/d2');
  });

  test('morning notifications for the week, at the chosen time', () {
    final plan = planBriefings(ledger, const ReminderPrefs(), now);
    expect(plan.length, 7);
    expect(plan.first.at, DateTime(2026, 12, 8, 8));
    expect(plan.first.body, contains('Due tomorrow: SBI Edu Loan'));
    expect(plan.first.body, contains('Gym: Pull'));
    expect(plan[1].body, contains('Due today: SBI Edu Loan'));
    expect(plan.where((p) => p.at.weekday == DateTime.sunday).single.body, contains('Rest day'));
    expect(planBriefings(ledger, const ReminderPrefs(briefing: false), now), isEmpty);
    final late = planBriefings(ledger, const ReminderPrefs(), DateTime(2026, 12, 8, 9));
    expect(late.first.at, DateTime(2026, 12, 9, 8)); // today's time has passed
    final back = ReminderPrefs.fromJson(const ReminderPrefs(briefing: false, briefingMinutes: 450).toJson());
    expect((back.briefing, back.briefingMinutes), (false, 450));
  });

  test('a year wraps up spending, loans and the gym', () {
    final y = wrapYear(ledger, spends, 2026);
    expect(y.spent, 7134 + 450 + 300 + 12000);
    expect(y.topCategories.first.key, 'Rent');
    expect(y.biggest!.what, 'Rent');
    expect(y.favouritePlace, 'Swiggy');
    expect(y.favouriteCount, 2);
    expect(y.priciestMonth, DateTime(2026, 12));
    expect(y.paid, 7134 + 3923); // not the money paid before DueTrack
    expect(y.payments, 2);
    expect(y.loansCleared, ['Slice']);
    expect(y.workouts, 1);
    expect(y.heaviestLift, 'Incline DB Press');
    expect(y.heaviestKg, 22.5);
    expect((y.weightStart, y.weightEnd), (74, 72.5));
    expect(wrapYear(ledger, spends, 2025).isEmpty, isTrue);
  });

  test('loans paid off in bulk later count in the year they were due', () {
    final old = Account(id: 'nv', type: AccountType.shortTerm, name: 'Navi Loan', createdAt: DateTime(2026));
    final l = ledger.copyWith(
      accounts: [...ledger.accounts, old],
      dues: [
        ...ledger.dues,
        Due(id: 'n1', accountId: 'nv', title: 'EMI', dueDate: DateTime(2025, 11, 7), amount: 2000),
      ],
      payments: [
        ...ledger.payments,
        // Marked paid when it was added to the app in 2026.
        Payment(id: 'pn', dueId: 'n1', accountId: 'nv', amount: 2000, paidOn: DateTime(2026, 2, 1)),
      ],
    );
    final y26 = wrapYear(l, spends, 2026), y25 = wrapYear(l, spends, 2025);
    expect(y26.loansCleared, ['Slice']);
    expect(y26.paid, 7134 + 3923);
    expect(y25.loansCleared, ['Navi Loan']);
    expect(y25.paid, 2000);
  });

  test('the assistant sees loans, dues, expenses and workouts as text', () {
    final ctx = assistantContext(ledger, spends, now: now);
    expect(ctx, contains('Tuesday 8 December 2026'));
    expect(ctx, contains('SBI Edu Loan | loan | ₹7,134'));
    expect(ctx, contains('9 Dec 2026 | SBI Edu Loan | ₹7,134'));
    expect(ctx, contains('7 Dec 2026 | Rent | Rent | ₹12,000'));
    expect(ctx, contains('Incline DB Press 22.5×8'));
    expect(ctx, isNot(contains('Paid before DueTrack')));
  });

  test('answers render **bold** and bullets', () {
    final spans = richSpans('You spent **₹750** on food:\n* Swiggy ₹450');
    expect(spans.map((s) => s.text).join(), 'You spent ₹750 on food:\n•  Swiggy ₹450');
    expect(spans[1].style?.fontWeight, isNotNull);
  });
}
