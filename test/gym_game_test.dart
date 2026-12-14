import 'package:duetrack/src/data/models.dart';
import 'package:duetrack/src/gym/exercise_guides.dart';
import 'package:duetrack/src/gym/gym_game.dart';
import 'package:duetrack/src/gym/gym_plan.dart';
import 'package:flutter_test/flutter_test.dart';

Workout w(String id, String day, DateTime date, List<GymSet> sets, {bool done = true}) =>
    Workout(id: id, day: day, date: date, sets: sets, finishedAt: done ? date : null);

GymSet s(String ex, double kg, int reps) => GymSet(exercise: ex, kg: kg, reps: reps);

void main() {
  test('levels need more XP each time', () {
    expect([for (var l = 1; l <= 5; l++) xpForLevel(l)], [0, 250, 750, 1500, 2500]);
    expect(levelForXp(0), 1);
    expect(levelForXp(249), 1);
    expect(levelForXp(250), 2);
    expect(levelForXp(2600), 5);
    expect(levelTitle(1), 'Rookie');
    expect(levelTitle(5), 'Grinder');
    expect(levelTitle(25), 'Legend');
  });

  test('XP comes from sets, finished workouts and new bests', () {
    final l = Ledger(
      workouts: [
        w('a', 'push', DateTime(2026, 12, 1), [s('Leg Press', 100, 10), s('Leg Press', 100, 10)]),
        // heavier: a new best, counted once even with two heavier sets
        w('b', 'legs', DateTime(2026, 12, 3), [
          s('Leg Press', 110, 8),
          s('Leg Press', 120, 6),
          s('Calf Raise', 40, 12),
        ]),
        w('c', 'pull', DateTime(2026, 12, 4), [s('Leg Press', 90, 10)], done: false),
      ],
    );
    final st = l.gymStats(now: DateTime(2026, 12, 4));
    expect(st.sets, 6);
    expect(st.workouts, 2);
    expect(st.bests, 1);
    expect(st.bestsByWorkout, {
      'b': ['Leg Press'],
    });
    expect(st.xp, 6 * xpPerSet + 2 * xpPerWorkout + xpPerBest);
    expect(st.volume, 2000 + 880 + 720 + 480 + 900);
  });

  test('streak allows one rest day and ends after two', () {
    final days = [1, 2, 4, 5, 6, 8]; // gaps of at most one rest day
    final l = Ledger(
      workouts: [
        for (final d in days) w('$d', 'push', DateTime(2026, 12, d), [s('Calf Raise', 40, 12)]),
      ],
    );
    expect(l.gymStats(now: DateTime(2026, 12, 9)).streak, 6);
    expect(l.gymStats(now: DateTime(2026, 12, 10)).streak, 6);
    expect(l.gymStats(now: DateTime(2026, 12, 11)).streak, 0);
    expect(l.gymStats(now: DateTime(2026, 12, 11)).bestStreak, 6);
  });

  test('a full week of 6 days gives bonus XP and a badge', () {
    final l = Ledger(
      workouts: [
        for (var d = 7; d <= 12; d++) w('$d', gymPlan[d % 5].id, DateTime(2026, 12, d), [s('Calf Raise', 40, 12)]),
      ],
    );
    final st = l.gymStats(now: DateTime(2026, 12, 12));
    expect(st.fullWeeks, 1);
    expect(st.planDaysDone, 5);
    expect(st.unlocked.map((b) => b.id), containsAll(['first', 'loop', 'week']));
    expect(st.unlocked.map((b) => b.id), isNot(contains('ten')));
    expect(st.xp, 6 * (xpPerSet + xpPerWorkout) + xpPerFullWeek);
  });

  test('finishing a workout reports what it earned', () {
    final a = w('a', 'push', DateTime(2026, 12, 1), [s('Leg Press', 100, 10)]);
    final b = w('b', 'legs', DateTime(2026, 12, 2), [s('Leg Press', 105, 10), s('Leg Press', 105, 9)]);
    final r = WorkoutReward.between(Ledger(workouts: [a]).gymStats(), Ledger(workouts: [a, b]).gymStats(), 'b');
    expect(r.xp, 2 * xpPerSet + xpPerWorkout + xpPerBest);
    expect(r.bests, ['Leg Press']);
    expect(r.streak, greaterThanOrEqualTo(0));
    expect(r.newBadges, isEmpty);
  });

  test('every exercise in the plan has a how-to guide', () {
    for (final d in gymPlan) {
      for (final e in d.exercises) {
        final g = guideFor(e.name);
        expect(g, isNotNull, reason: e.name);
        expect(g!.steps.length, greaterThanOrEqualTo(3), reason: e.name);
        expect(g.videoUrl.host, 'www.youtube.com');
      }
    }
  });

  test('every exercise links to its MuscleWiki page', () {
    for (final d in gymPlan) {
      for (final e in d.exercises) {
        final url = muscleWikiUrl(e.name);
        expect(url, isNotNull, reason: e.name);
        expect(url.toString(), startsWith('https://musclewiki.com/exercise/'));
      }
    }
    expect(muscleWikiUrl('Not in the plan'), isNull);
  });

  test('a workout logged for a past day counts on that day', () {
    final today = DateTime(2026, 12, 9);
    final logged = w('a', 'push', DateTime(2026, 12, 9), [s('Calf Raise', 40, 12)]);
    final moved = logged.copyWith(date: DateTime(2026, 12, 7, 12));
    expect(moved.sets.single.kg, 40);
    expect(moved.finished, isTrue);
    final l = Ledger(
      workouts: [
        moved,
        w('b', 'pull', DateTime(2026, 12, 8), [s('Lat Pulldown', 50, 10)]),
      ],
    );
    expect(l.gymDaysThisWeek(now: today), {1, 2});
    expect(l.gymStats(now: today).streak, 2);
    expect(l.nextDay().id, 'legs');
  });
}
