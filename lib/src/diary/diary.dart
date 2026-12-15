import 'package:intl/intl.dart';

import '../data/models.dart';
import '../gym/gym_game.dart';
import '../gym/gym_plan.dart';
import '../gym/gym_progress.dart';
import '../notifications/reminder_plan.dart';
import '../notifications/reminder_prefs.dart';
import '../sheets/sheet_table.dart';
import '../sheets/spend_log.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
String _money(double v) => _inr.format(v);

/// One expense from the spending sheet.
typedef SpendEntry = ({DateTime date, String what, String category, double amount});

/// Every dated expense in a spending log, oldest first.
List<SpendEntry> spendEntries(SheetTable? t) {
  if (t == null) return const [];
  final desc = descriptionColumnOf(t), tag = t.tagColumn;
  final out = <SpendEntry>[];
  for (final r in t.rows) {
    if (r.slot) continue;
    final d = t.dateOf(r), a = t.amountOf(r);
    if (d == null || a == null || a == 0) continue;
    out.add((
      date: d,
      what: desc == null ? '' : r.cell(desc.index).trim(),
      category: tag == null ? '' : r.cell(tag.index).trim(),
      amount: a,
    ));
  }
  return out..sort((a, b) => a.date.compareTo(b.date));
}

/// Payments that are real money paid, leaving out what was paid before the
/// app tracked the loan.
Iterable<Payment> _realPayments(Ledger l) => l.payments.where((p) => l.due(p.dueId)?.title != 'Paid before DueTrack');

// ---------------------------------------------------------------- Timeline

enum DayEventKind { spend, payment, workout, body }

class DayEvent {
  final DayEventKind kind;
  final String title;
  final String detail;
  final double? amount;
  final String? route;

  const DayEvent(this.kind, this.title, this.detail, {this.amount, this.route});
}

class DiaryDay {
  final DateTime date;
  final List<DayEvent> events;

  const DiaryDay(this.date, this.events);

  /// Money out that day: expenses and payments.
  double get spent => events
      .where((e) => e.kind == DayEventKind.spend || e.kind == DayEventKind.payment)
      .fold(0.0, (s, e) => s + (e.amount ?? 0));
}

/// Your days from [from] to [to] (inclusive), newest first, leaving out days
/// with nothing in them. An EMI that is both paid in the app and logged in
/// the sheet shows once, as the payment.
List<DiaryDay> timeline(Ledger ledger, List<SpendEntry> spends, {required DateTime from, required DateTime to}) {
  final start = _day(from), end = _day(to);
  bool inRange(DateTime d) => !_day(d).isBefore(start) && !_day(d).isAfter(end);
  final byDay = <DateTime, List<DayEvent>>{};
  void add(DateTime d, DayEvent e) => byDay.putIfAbsent(_day(d), () => []).add(e);

  final payments = _realPayments(ledger).where((p) => inRange(p.paidOn)).toList();
  for (final p in payments) {
    final name = ledger.account(p.accountId)?.name ?? 'Loan';
    add(
      p.paidOn,
      DayEvent(
        DayEventKind.payment,
        'Paid $name',
        ledger.due(p.dueId)?.title ?? 'Payment',
        amount: p.amount,
        route: '/account/${p.accountId}',
      ),
    );
  }
  for (final s in spends.where((s) => inRange(s.date))) {
    final dup = payments.any((p) => _day(p.paidOn) == _day(s.date) && (p.amount - s.amount).abs() < 1);
    if (dup) continue;
    add(
      s.date,
      DayEvent(
        DayEventKind.spend,
        s.what.isEmpty ? (s.category.isEmpty ? 'Expense' : s.category) : s.what,
        s.category,
        amount: s.amount,
      ),
    );
  }
  for (final w in ledger.workouts.where((w) => inRange(w.date) && w.sets.isNotEmpty)) {
    final kinds = {for (final s in w.sets) s.exercise}.length;
    add(
      w.date,
      DayEvent(
        DayEventKind.workout,
        '${planDay(w.day).name} workout${w.finished ? '' : ' (not finished)'}',
        '$kinds exercises · ${w.sets.length} sets · ${w.volume.round()} kg moved',
        route: '/gym/workout/${w.id}',
      ),
    );
  }
  for (final b in ledger.body.where((b) => inRange(b.date))) {
    final parts = [
      for (final (id, label, unit) in bodyMetrics)
        if (b.value(id) != null) '$label ${num1(b.value(id)!)} $unit',
    ];
    add(b.date, DayEvent(DayEventKind.body, 'Body check-in', parts.join(' · '), route: '/gym/body'));
  }
  final days = [for (final e in byDay.entries) DiaryDay(e.key, e.value)]..sort((a, b) => b.date.compareTo(a.date));
  for (final d in days) {
    d.events.sort((a, b) => a.kind.index.compareTo(b.kind.index));
  }
  return days;
}

// ---------------------------------------------------------------- Briefing

enum BriefKind { due, gym, money, body }

class BriefLine {
  final BriefKind kind;
  final String text;
  final String? route;

  /// Needs attention (overdue, due today, over the limit).
  final bool urgent;

  const BriefLine(this.kind, this.text, {this.route, this.urgent = false});
}

String _dueName(Ledger l, Due d) => l.account(d.accountId)?.name ?? d.title;

/// What today holds, for the card at the top of Home.
List<BriefLine> morningBriefing(
  Ledger ledger,
  List<SpendEntry>? spends, {
  required DateTime now,
  int restDay = 0,
  double? budget,
}) {
  final today = _day(now);
  final out = <BriefLine>[];

  // Payments.
  final open = ledger.openDues;
  final overdue = open.where((d) => _day(d.dueDate).isBefore(today)).toList();
  final dueToday = open.where((d) => _day(d.dueDate) == today).toList();
  final tomorrow = open.where((d) => _day(d.dueDate) == today.add(const Duration(days: 1))).toList();
  if (overdue.isNotEmpty) {
    final sum = overdue.fold(0.0, (s, d) => s + ledger.remainingFor(d));
    out.add(
      BriefLine(
        BriefKind.due,
        overdue.length == 1
            ? '${_dueName(ledger, overdue.first)} is overdue: ${_money(sum)}'
            : '${overdue.length} payments are overdue: ${_money(sum)}',
        route: overdue.length == 1 ? '/due/${overdue.first.id}' : '/calendar',
        urgent: true,
      ),
    );
  }
  for (final d in dueToday) {
    out.add(
      BriefLine(
        BriefKind.due,
        '${_dueName(ledger, d)} ${_money(ledger.remainingFor(d))} is due today',
        route: '/due/${d.id}',
        urgent: true,
      ),
    );
  }
  for (final d in tomorrow) {
    out.add(
      BriefLine(
        BriefKind.due,
        '${_dueName(ledger, d)} ${_money(ledger.remainingFor(d))} is due tomorrow',
        route: '/due/${d.id}',
      ),
    );
  }
  if (overdue.isEmpty && dueToday.isEmpty && tomorrow.isEmpty) {
    final next = open.where((d) => _day(d.dueDate).isAfter(today)).firstOrNull;
    out.add(
      BriefLine(
        BriefKind.due,
        next == null
            ? 'Nothing left to pay. Enjoy it 🎉'
            : 'Nothing due today. Next: ${_dueName(ledger, next)} ${_money(ledger.remainingFor(next))} on ${DateFormat('EEE d MMM').format(next.dueDate)}',
        route: next == null ? null : '/due/${next.id}',
      ),
    );
  }

  // Gym.
  final stats = ledger.gymStats(now: now);
  final done = ledger.doneToday(now: now);
  final openW = ledger.openWorkout(now: now);
  final streak = stats.streak > 1 ? ' · ${stats.streak}-day streak 🔥' : '';
  if (done != null) {
    out.add(BriefLine(BriefKind.gym, '${planDay(done.day).name} done today ✓$streak', route: '/gym'));
  } else if (openW != null && openW.sets.isNotEmpty) {
    out.add(
      BriefLine(BriefKind.gym, '${planDay(openW.day).name} in progress. Finish it to bank the XP', route: '/gym'),
    );
  } else if (today.weekday == restDay) {
    out.add(BriefLine(BriefKind.gym, 'Rest day. Recover well$streak', route: '/gym'));
  } else if (ledger.workouts.isNotEmpty) {
    out.add(BriefLine(BriefKind.gym, 'Gym today: ${ledger.nextDay().name}$streak', route: '/gym'));
  }

  // Money.
  if (spends != null) {
    final y = today.subtract(const Duration(days: 1));
    // Everyday spending only: an EMI paid yesterday would swamp the number.
    final yesterday = spends
        .where((s) => _day(s.date) == y && !isEmiCategory(s.category))
        .fold(0.0, (t, s) => t + s.amount);
    final month = spends
        .where((s) => s.date.year == today.year && s.date.month == today.month)
        .fold(0.0, (t, s) => t + s.amount);
    var text = yesterday == 0 ? 'Nothing logged yesterday' : 'You spent ${_money(yesterday)} yesterday';
    var urgent = false;
    if (budget != null && budget > 0) {
      final pct = (month / budget * 100).round();
      text += ' · $pct% of your ${DateFormat('MMMM').format(today)} limit used';
      urgent = pct >= 100;
    }
    out.add(BriefLine(BriefKind.money, text, route: '/spending', urgent: urgent));
  }

  // Body: only for people who weigh in, once a week.
  final lastBody = ledger.bodyByDate.lastOrNull;
  if (lastBody != null && today.difference(_day(lastBody.date)).inDays >= 7) {
    out.add(const BriefLine(BriefKind.body, "It's been a week. Weigh in this morning", route: '/gym/body'));
  }
  return out;
}

/// The morning notification for the next 7 days, at [ReminderPrefs.briefingMinutes].
List<PlannedReminder> planBriefings(
  Ledger ledger,
  ReminderPrefs prefs,
  DateTime now, {
  String? Function(DateTime day)? money,
}) {
  if (!prefs.briefing) return const [];
  final today = _day(now);
  final next = ledger.workouts.isEmpty ? null : ledger.nextDay();
  final out = <PlannedReminder>[];
  for (var i = 0; i < 7; i++) {
    final day = today.add(Duration(days: i));
    final at = DateTime(day.year, day.month, day.day, prefs.briefingMinutes ~/ 60, prefs.briefingMinutes % 60);
    if (!at.isAfter(now)) continue;
    final due = ledger.openDues.where((d) => _day(d.dueDate) == day).toList();
    final soon = ledger.openDues.where((d) => _day(d.dueDate) == day.add(const Duration(days: 1))).toList();
    final parts = <String>[
      ?money?.call(day),
      if (due.isNotEmpty)
        'Due today: ${due.map((d) => '${_dueName(ledger, d)} ${_money(ledger.remainingFor(d))}').join(', ')}.',
      if (due.isEmpty && soon.isNotEmpty)
        'Due tomorrow: ${soon.map((d) => '${_dueName(ledger, d)} ${_money(ledger.remainingFor(d))}').join(', ')}.',
      if (due.isEmpty && soon.isEmpty) 'Nothing due today.',
      if (next != null)
        day.weekday == prefs.restDay ? 'Rest day.' : 'Gym: ${i == 0 ? next.name : 'your next workout'}.',
    ];
    out.add(
      PlannedReminder(at: at, title: 'Good morning ☀️', body: '${parts.join(' ')} Tap for your day.', payload: '/'),
    );
  }
  return out;
}

// ---------------------------------------------------------------- Year wrapped

/// The year a payment belongs to. One marked paid long after it fell due
/// (say, when old loans were added in one go) counts in its due date's year.
int _paymentYear(Ledger l, Payment p) {
  final due = l.due(p.dueId)?.dueDate;
  if (due == null || p.paidOn.difference(due).inDays <= 31) return p.paidOn.year;
  return due.year;
}

class YearWrap {
  final int year;

  // Money out.
  final double spent;
  final int expenses;
  final List<MapEntry<String, double>> topCategories;
  final SpendEntry? biggest;
  final String? favouritePlace;
  final int favouriteCount;
  final DateTime? priciestMonth;
  final double priciestMonthSpent;

  // Loans.
  final double paid;
  final int payments;
  final List<String> loansCleared;

  // Gym.
  final int workouts;
  final int sets;
  final double volume;
  final int bestStreak;
  final int level;
  final String levelTitle;
  final String? heaviestLift;
  final double heaviestKg;
  final String? favouriteWorkout;

  // Body.
  final double? weightStart;
  final double? weightEnd;

  const YearWrap({
    required this.year,
    required this.spent,
    required this.expenses,
    required this.topCategories,
    required this.biggest,
    required this.favouritePlace,
    required this.favouriteCount,
    required this.priciestMonth,
    required this.priciestMonthSpent,
    required this.paid,
    required this.payments,
    required this.loansCleared,
    required this.workouts,
    required this.sets,
    required this.volume,
    required this.bestStreak,
    required this.level,
    required this.levelTitle,
    required this.heaviestLift,
    required this.heaviestKg,
    required this.favouriteWorkout,
    required this.weightStart,
    required this.weightEnd,
  });

  bool get hasMoney => expenses > 0;
  bool get hasLoans => payments > 0;
  bool get hasGym => workouts > 0;
  bool get hasBody => weightStart != null && weightEnd != null;
  bool get isEmpty => !hasMoney && !hasLoans && !hasGym;
}

YearWrap wrapYear(Ledger ledger, List<SpendEntry> spends, int year) {
  bool inYear(DateTime d) => d.year == year;
  final ys = spends.where((s) => inYear(s.date)).toList();
  final byCat = <String, double>{}, byMonth = <int, double>{}, byPlace = <String, int>{};
  for (final s in ys) {
    if (s.category.isNotEmpty) byCat.update(s.category, (v) => v + s.amount, ifAbsent: () => s.amount);
    byMonth.update(s.date.month, (v) => v + s.amount, ifAbsent: () => s.amount);
    final place = s.what.trim().toLowerCase();
    if (place.isNotEmpty) byPlace.update(place, (v) => v + 1, ifAbsent: () => 1);
  }
  final cats = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final month = byMonth.entries.fold<MapEntry<int, double>?>(null, (m, e) => m == null || e.value > m.value ? e : m);
  final place = byPlace.entries.fold<MapEntry<String, int>?>(null, (m, e) => m == null || e.value > m.value ? e : m);
  String? placeName;
  if (place != null && place.value > 1) {
    placeName = ys.lastWhere((s) => s.what.trim().toLowerCase() == place.key).what.trim();
  }

  final pays = _realPayments(ledger).where((p) => _paymentYear(ledger, p) == year).toList();
  final cleared = <String>[
    for (final a in ledger.accounts)
      if (ledger.duesFor(a.id).isNotEmpty &&
          ledger.outstandingFor(a.id) < .01 &&
          ledger.duesFor(a.id).last.dueDate.year == year)
        a.name,
  ];

  final end = DateTime(year, 12, 31, 23, 59);
  final yearWorkouts = ledger.workouts.where((w) => inYear(w.date) && w.sets.isNotEmpty).toList();
  final yearStats = ledger.copyWith(workouts: yearWorkouts).gymStats(now: end);
  final allStats = ledger
      .copyWith(workouts: ledger.workouts.where((w) => !w.date.isAfter(end)).toList())
      .gymStats(now: end);
  String? heaviest;
  var heaviestKg = 0.0;
  final dayCount = <String, int>{};
  for (final w in yearWorkouts) {
    dayCount.update(w.day, (v) => v + 1, ifAbsent: () => 1);
    for (final s in w.sets) {
      if (s.kg > heaviestKg) {
        heaviestKg = s.kg;
        heaviest = s.exercise;
      }
    }
  }
  final favDay = dayCount.entries.fold<MapEntry<String, int>?>(null, (m, e) => m == null || e.value > m.value ? e : m);

  final weights = ledger.bodyWith('weight').where((b) => inYear(b.date)).toList();

  return YearWrap(
    year: year,
    spent: ys.fold(0.0, (t, s) => t + s.amount),
    expenses: ys.length,
    topCategories: cats.take(3).toList(),
    biggest: ys.isEmpty ? null : ys.reduce((a, b) => b.amount > a.amount ? b : a),
    favouritePlace: placeName,
    favouriteCount: place?.value ?? 0,
    priciestMonth: month == null ? null : DateTime(year, month.key),
    priciestMonthSpent: month?.value ?? 0,
    paid: pays.fold(0.0, (t, p) => t + p.amount),
    payments: pays.length,
    loansCleared: cleared,
    workouts: yearWorkouts.length,
    sets: yearStats.sets,
    volume: yearStats.volume,
    bestStreak: yearStats.bestStreak,
    level: allStats.level,
    levelTitle: allStats.title,
    heaviestLift: heaviest,
    heaviestKg: heaviestKg,
    favouriteWorkout: favDay == null ? null : planDay(favDay.key).name,
    weightStart: weights.firstOrNull?.weight,
    weightEnd: weights.length > 1 ? weights.last.weight : null,
  );
}

// ---------------------------------------------------------------- Assistant

/// Everything the assistant may use to answer, as plain text. Kept compact:
/// a year of expenses and payments, upcoming dues, and gym and body logs.
String assistantContext(Ledger ledger, List<SpendEntry> spends, {required DateTime now}) {
  final d = DateFormat('d MMM yyyy');
  final b = StringBuffer()
    ..writeln('Today is ${DateFormat('EEEE d MMMM yyyy').format(now)}. Money is in Indian rupees (₹).')
    ..writeln();

  b.writeln('LOANS AND CARDS (name | type | EMI | left to pay | paid so far | next due):');
  for (final a in ledger.accounts) {
    final next = ledger.duesFor(a.id).where((x) => !ledger.isPaid(x)).firstOrNull;
    b.writeln(
      '${a.name} | ${a.type.name} | ${a.emi == null ? '-' : _money(a.emi!)} | ${_money(ledger.outstandingFor(a.id))} | '
      '${(ledger.paidShareFor(a.id) * 100).round()}% | ${next == null ? 'none' : '${d.format(next.dueDate)} ${_money(ledger.remainingFor(next))}'}',
    );
  }
  b.writeln('Total left on all loans: ${_money(ledger.totalOutstanding)}');
  final last = ledger.openDues.lastOrNull;
  if (last != null) b.writeln('Last open due (debt-free date): ${d.format(last.dueDate)}');
  b.writeln();

  b.writeln('UPCOMING DUES, next 90 days (date | loan | amount):');
  final horizon = now.add(const Duration(days: 90));
  for (final x in ledger.openDues.where((x) => x.dueDate.isBefore(horizon))) {
    b.writeln('${d.format(x.dueDate)} | ${_dueName(ledger, x)} | ${_money(ledger.remainingFor(x))}');
  }
  b.writeln();

  final yearAgo = now.subtract(const Duration(days: 366));
  b.writeln('PAYMENTS MADE, last 12 months (date | loan | amount):');
  final pays = _realPayments(ledger).where((p) => p.paidOn.isAfter(yearAgo)).toList()
    ..sort((x, y) => x.paidOn.compareTo(y.paidOn));
  for (final p in pays) {
    b.writeln('${d.format(p.paidOn)} | ${ledger.account(p.accountId)?.name ?? '?'} | ${_money(p.amount)}');
  }
  b.writeln();

  final recent = spends.where((s) => s.date.isAfter(yearAgo)).toList();
  final shown = recent.length > 2500 ? recent.sublist(recent.length - 2500) : recent;
  b.writeln('EXPENSES from the spending sheet, last 12 months (date | what | category | amount):');
  for (final s in shown) {
    b.writeln('${d.format(s.date)} | ${s.what} | ${s.category} | ${_money(s.amount)}');
  }
  b.writeln();

  if (ledger.goals.isNotEmpty) {
    b.writeln('SAVINGS GOALS (name | saved | target | deadline):');
    for (final g in ledger.goals) {
      b.writeln(
        '${g.name} | ${_money(g.saved)} | ${_money(g.target)} | ${g.deadline == null ? '-' : d.format(g.deadline!)}',
      );
    }
    b.writeln();
  }

  if (ledger.workouts.isNotEmpty) {
    final s = ledger.gymStats(now: now);
    b.writeln(
      'GYM: level ${s.level} (${s.title}), ${s.xp} XP, streak ${s.streak} days, ${s.workouts} workouts, '
      'next workout in the plan: ${ledger.nextDay().name}.',
    );
    b.writeln('WORKOUTS (date | workout | sets as exercise kg×reps):');
    for (final w in [...ledger.workouts]..sort((x, y) => x.date.compareTo(y.date))) {
      if (w.sets.isEmpty || w.date.isBefore(yearAgo)) continue;
      b.writeln(
        '${d.format(w.date)} | ${planDay(w.day).name} | ${w.sets.map((x) => '${x.exercise} ${num1(x.kg)}×${x.reps}').join('; ')}',
      );
    }
    b.writeln();
  }

  if (ledger.body.isNotEmpty) {
    b.writeln('BODY CHECK-INS (date | measurements):');
    for (final e in ledger.bodyByDate) {
      b.writeln(
        '${d.format(e.date)} | ${[for (final (id, label, unit) in bodyMetrics)
          if (e.value(id) != null) '$label ${num1(e.value(id)!)} $unit'].join(', ')}',
      );
    }
  }
  return b.toString();
}
