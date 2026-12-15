import '../data/models.dart';
import '../notifications/reminder_plan.dart';
import '../notifications/reminder_prefs.dart';
import 'gym_game.dart';
import 'gym_plan.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime _at(DateTime day, int minutes) => DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);

/// When the streak warning goes out, the evening of your rest day.
const streakAlertMinutes = 21 * 60;

/// When the weekly summary goes out on Sunday.
const weeklyMinutes = 20 * 60;

/// Gym nudges for the next week: your gym time on training days, a warning
/// the evening before a streak would end, and the Sunday summary.
/// Pure function, so it can be tested without a device.
List<PlannedReminder> planGymReminders(Ledger ledger, ReminderPrefs prefs, DateTime now) {
  final out = <PlannedReminder>[];
  final today = _day(now);
  final trainedDays = {
    for (final w in ledger.workouts)
      if (w.sets.isNotEmpty) _day(w.date),
  };
  final last = trainedDays.fold<DateTime?>(null, (m, d) => m == null || d.isAfter(m) ? d : m);
  final streak = ledger.gymStats(now: now).streak;
  // With one rest day allowed, the streak ends if you skip the day after it.
  final lastChance = streak > 0 && last != null ? last.add(const Duration(days: 2)) : null;
  final next = ledger.nextDay();

  if (prefs.gym) {
    for (var d = 0; d < 7; d++) {
      final day = today.add(Duration(days: d));
      if (trainedDays.contains(day)) continue;
      final isLastChance = day == lastChance;
      if (day.weekday == prefs.restDay && !isLastChance) continue;
      final at = _at(day, prefs.gymMinutes);
      if (!at.isAfter(now)) continue;
      out.add(
        isLastChance
            ? PlannedReminder(
                at: at,
                title: 'Keep your $streak-day streak 🔥',
                body: 'Train today or it resets. Next up: ${next.name}.',
                payload: '/gym',
              )
            : PlannedReminder(
                at: at,
                title: 'Gym time: ${next.name}',
                body: d == 0 && streak >= 6
                    ? '$streak days in a row 💪 Train if you feel fresh, or take a rest day: muscles grow while you rest.'
                    : '${next.focus} · ${next.exercises.length} exercises. Tap to start.',
                payload: '/gym',
              ),
      );
    }
  }

  if (prefs.streakAlert && lastChance != null) {
    final at = _at(lastChance.subtract(const Duration(days: 1)), streakAlertMinutes);
    if (at.isAfter(now)) {
      out.add(
        PlannedReminder(
          at: at,
          title: 'Your $streak-day streak ends tomorrow',
          body: 'Rest tonight, but train tomorrow to keep it going.',
          payload: '/gym',
        ),
      );
    }
  }

  if (prefs.weekly && trainedDays.isNotEmpty) {
    var sunday = today.add(Duration(days: DateTime.sunday - today.weekday));
    if (!_at(sunday, weeklyMinutes).isAfter(now)) sunday = sunday.add(const Duration(days: 7));
    out.add(
      PlannedReminder(
        at: _at(sunday, weeklyMinutes),
        title: 'Your week in the gym',
        body: 'Workouts, kg moved, new bests and XP. Tap to see it and share it.',
        payload: '/gym/week',
      ),
    );
  }
  return out;
}
