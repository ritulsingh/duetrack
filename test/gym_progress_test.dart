import 'package:duetrack/src/cloud/ledger_merge.dart';
import 'package:duetrack/src/data/models.dart';
import 'package:duetrack/src/gym/gym_game.dart';
import 'package:duetrack/src/gym/gym_progress.dart';
import 'package:duetrack/src/gym/gym_reminders.dart';
import 'package:duetrack/src/notifications/reminder_prefs.dart';
import 'package:flutter_test/flutter_test.dart';

Workout w(String id, String day, DateTime date, List<GymSet> sets, {bool done = true}) =>
    Workout(id: id, day: day, date: date, sets: sets, finishedAt: done ? date : null);

GymSet s(String ex, double kg, int reps) => GymSet(exercise: ex, kg: kg, reps: reps);

void main() {
  final ledger = Ledger(
    workouts: [
      w('a', 'push', DateTime(2026, 11, 30), [s('Leg Press', 100, 10), s('Leg Press', 110, 8)]), // Mon
      w('b', 'pull', DateTime(2026, 12, 2), [s('Lat Pulldown', 50, 10)]), // Wed
      w('c', 'legs', DateTime(2026, 12, 7), [s('Leg Press', 120, 8), s('Leg Press', 120, 6)]), // next Mon
    ],
  );

  test('each lift lists its sessions and how much it went up', () {
    final lifts = ledger.lifts();
    expect(lifts.map((l) => l.exercise), ['Leg Press', 'Lat Pulldown']);
    final legPress = lifts.first;
    expect(legPress.sessions.length, 2);
    expect(legPress.first.topKg, 110);
    expect(legPress.bestKg, 120);
    expect(legPress.gainKg, 10);
    expect(estimatedMax(100, 1), 100);
    expect(estimatedMax(100, 10), closeTo(133.3, .1));
    expect(legPress.last.volume, 120 * 8 + 120 * 6);
  });

  test('a week adds up its workouts, XP and new bests', () {
    final first = ledger.weekSummary(DateTime(2026, 11, 30));
    expect(first.days, 2);
    expect(first.sets, 3);
    expect(first.volume, 1000 + 880 + 500);
    expect(first.bests, 0);
    expect(first.xp, 3 * xpPerSet + 2 * xpPerWorkout);
    expect(first.topExercise, 'Leg Press');

    final second = ledger.weekSummary(weekStart(DateTime(2026, 12, 9)));
    expect(second.start, DateTime(2026, 12, 7));
    expect(second.days, 1);
    expect(second.bestLifts, ['Leg Press']);
    expect(second.xp, 2 * xpPerSet + xpPerWorkout + xpPerBest);
  });

  test('body check-ins save, merge and keep empty fields out', () {
    final a = BodyEntry(id: 'a', date: DateTime(2026, 12, 1), weight: 72.5, waist: 84);
    final b = BodyEntry(id: 'b', date: DateTime(2026, 12, 8), weight: 71.8);
    final back = Ledger.fromJson(Ledger(body: [a]).toJson());
    expect(back.body.single.weight, 72.5);
    expect(back.body.single.chest, isNull);
    expect(a.toJson().containsKey('chest'), isFalse);
    final merged = mergeLedgers(Ledger(body: [a]), Ledger(body: [b]));
    expect(merged.bodyWith('weight').map((e) => e.weight), [72.5, 71.8]);
    expect(merged.bodyWith('waist').length, 1);
    expect(hasUserData(Ledger(body: [b])), isTrue);
    expect(num1(72.0), '72');
    expect(num1(71.8), '71.8');
  });

  group('gym reminders', () {
    const prefs = ReminderPrefs(); // 6 PM, Sunday rest, streak warning and weekly on
    // Trained Mon 7 and Tue 8 Dec; it's Tue 8 Dec, 10 AM.
    final l = Ledger(
      workouts: [
        w('a', 'push', DateTime(2026, 12, 7), [s('Leg Press', 100, 10)]),
        w('b', 'pull', DateTime(2026, 12, 8), [s('Lat Pulldown', 50, 10)]),
      ],
    );
    final now = DateTime(2026, 12, 8, 10);
    final plan = planGymReminders(l, prefs, now);

    test('skips today once trained, and the rest day', () {
      final gymTimes = plan.where((r) => r.payload == '/gym' && r.at.hour == 18).map((r) => r.at.day).toList();
      expect(gymTimes, [9, 11, 12, 10, 14].toList()..sort());
      expect(gymTimes.contains(13), isFalse); // Sunday
      expect(gymTimes.contains(8), isFalse); // already trained today
    });

    test('warns the evening before the streak ends, and says it on the last day', () {
      final warn = plan.where((r) => r.at.hour == 21).single;
      expect(warn.at, DateTime(2026, 12, 9, 21));
      expect(warn.title, 'Your 2-day streak ends tomorrow');
      final lastDay = plan.firstWhere((r) => r.at == DateTime(2026, 12, 10, 18));
      expect(lastDay.title, contains('Keep your 2-day streak'));
    });

    test('weekly summary on Sunday at 8 PM', () {
      final weekly = plan.where((r) => r.payload == '/gym/week').single;
      expect(weekly.at, DateTime(2026, 12, 13, 20));
    });

    test('nothing when switched off or with no workouts', () {
      final off = prefs.copyWith(gym: false, streakAlert: false, weekly: false);
      expect(planGymReminders(l, off, now), isEmpty);
      final fresh = planGymReminders(const Ledger(), prefs, now);
      expect(fresh.every((r) => r.title.startsWith('Gym time')), isTrue);
    });

    test('settings survive saving', () {
      final p = ReminderPrefs.fromJson(prefs.copyWith(gymMinutes: 7 * 60, restDay: 0, weekly: false).toJson());
      expect(p.gymMinutes, 7 * 60);
      expect(p.restDay, 0);
      expect(p.weekly, isFalse);
      expect(ReminderPrefs.fromJson(const {}).gym, isTrue);
    });
  });
}
