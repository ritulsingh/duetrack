import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../data/store.dart';
import '../notifications/reminder_plan.dart';
import '../notifications/reminder_prefs.dart';
import '../sheets/cashflow.dart';
import '../sheets/people_money.dart';
import '../ui/screens/diary_screen.dart';

/// Where this pay cycle stands, or null until salary, loans and the sheet
/// are all known.
final cashFlowProvider = Provider<CashFlow?>((ref) {
  final salary = ref.watch(salaryProvider);
  final ledger = ref.watch(ledgerProvider).value;
  final entries = ref.watch(spendEntriesProvider);
  if (salary == null || ledger == null || entries == null) return null;
  return cashFlow(salary, ledger, entries, DateTime.now(), received: ref.watch(receivedProvider));
});

final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
String _money(double v) => _inr.format(v.roundToDouble());

/// The morning briefing's money line for [day], e.g. "₹1,200 safe to spend today."
String? safeLine(CashFlow? f, DateTime day, DateTime now) {
  if (f == null) return null;
  if (f.free <= 0) return 'Money is tight till payday: spend only what you must.';
  final v = safeOn(f, day, now);
  if (v <= 0) return null;
  final today = _sameDay(day, now);
  return '${_money(v.floorToDouble())} safe to spend${today ? ' today' : ''}.';
}

/// Tonight's wrap-up once something is logged: how today went against the
/// safe amount. Sent at [minutes] past midnight, if that's still ahead.
PlannedReminder? nightSummary(CashFlow? f, DateTime now, int minutes) {
  if (f == null || f.free + f.spentToday <= 0) return null;
  final at = DateTime(now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
  if (!at.isAfter(now)) return null;
  final s = safeToday(f);
  final tomorrow = safeOn(f, now.add(const Duration(days: 1)), now);
  final title = s.spent <= 0
      ? 'No spend today 🎉'
      : s.left >= 0
      ? 'You spent ${_money(s.spent)} of ${_money(s.daily.floorToDouble())} today 👍'
      : '${_money(-s.left)} over today\'s ${_money(s.daily.floorToDouble())}';
  final next = tomorrow > 0 ? '${_money(tomorrow.floorToDouble())} safe tomorrow. ' : '';
  return PlannedReminder(at: at, title: title, body: '${next}Tap to add anything you missed.', payload: '/today');
}

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

DateTime _at(DateTime day, int minutes) => DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);

/// A heads-up the day before each subscription renews, at the usual
/// reminder time (or the same day, if it renews today and that's still ahead).
List<PlannedReminder> planSubReminders(List<Sub> subs, int minutes, DateTime now) {
  final out = <PlannedReminder>[];
  for (final s in subs) {
    var charge = nextCharge(s, now);
    for (var i = 0; i < 2; i++) {
      final eve = _at(charge.subtract(const Duration(days: 1)), minutes);
      final onDay = _at(charge, minutes);
      if (eve.isAfter(now)) {
        out.add(
          PlannedReminder(
            at: eve,
            title: '${s.name} renews tomorrow',
            body: '${_money(s.amount)} will be charged. Cancel today if you don\'t use it.',
            payload: '/subscriptions',
          ),
        );
      } else if (onDay.isAfter(now)) {
        out.add(
          PlannedReminder(
            at: onDay,
            title: '${s.name} renews today',
            body: '${_money(s.amount)} · tap to see all your subscriptions.',
            payload: '/subscriptions',
          ),
        );
      }
      charge = nextCharge(s, charge.add(const Duration(days: 1)));
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out.take(20).toList();
}

/// Sunday evening: your week in money and the gym.
PlannedReminder? planWeekReview(DateTime now, {int minutes = 19 * 60 + 30}) {
  final today = DateTime(now.year, now.month, now.day);
  var sunday = today.add(Duration(days: DateTime.sunday - today.weekday));
  if (!_at(sunday, minutes).isAfter(now)) sunday = sunday.add(const Duration(days: 7));
  return PlannedReminder(
    at: _at(sunday, minutes),
    title: 'Your week in review',
    body: 'What you spent, gym days and what\'s due next week. Tap to see it.',
    payload: '/week',
  );
}

/// Reminders beyond loans and the gym: subscriptions and the Sunday review.
final extraRemindersProvider = Provider<List<PlannedReminder>>((ref) {
  final prefs = ref.watch(reminderPrefsProvider).value ?? const ReminderPrefs();
  final now = DateTime.now();
  return [
    if (prefs.dues) ...planSubReminders(ref.watch(subsProvider), prefs.dueMinutes, now),
    if (prefs.weekly) ?planWeekReview(now),
  ];
});
