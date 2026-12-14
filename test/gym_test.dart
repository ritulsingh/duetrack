import 'package:duetrack/src/cloud/ledger_merge.dart';
import 'package:duetrack/src/data/models.dart';
import 'package:duetrack/src/gym/gym_plan.dart';
import 'package:flutter_test/flutter_test.dart';

Workout w(String id, String day, DateTime date, List<GymSet> sets, {bool done = true}) =>
    Workout(id: id, day: day, date: date, sets: sets, finishedAt: done ? date : null);

GymSet s(String ex, double kg, int reps) => GymSet(exercise: ex, kg: kg, reps: reps);

void main() {
  test('the plan has 5 workouts that run in a loop', () {
    expect(gymPlan.map((d) => d.name), ['Push', 'Pull', 'Legs', 'Chest · Back · Arms', 'Shoulders + Legs']);
    expect(const Ledger().nextDay().id, 'push');
    final afterPull = Ledger(workouts: [w('1', 'pull', DateTime(2026, 12, 1), [])]);
    expect(afterPull.nextDay().id, 'legs');
    final afterLast = Ledger(workouts: [w('1', 'shoulders-legs', DateTime(2026, 12, 1), [])]);
    expect(afterLast.nextDay().id, 'push');
    final leftEmpty = Ledger(
      workouts: [
        w('1', 'pull', DateTime(2026, 12, 1), [s('Lat Pulldown', 50, 10)]),
        w('2', 'legs', DateTime(2026, 12, 2), [], done: false),
      ],
    );
    expect(leftEmpty.nextDay().id, 'legs');
  });

  test('last time shows the most recent sets of that exercise, from any day', () {
    final l = Ledger(
      workouts: [
        w('a', 'pull', DateTime(2026, 12, 1), [s('Seated Row', 40, 10), s('Seated Row', 40, 9)]),
        w('b', 'upper', DateTime(2026, 12, 4), [s('Seated Row', 45, 10)]),
        w('c', 'upper', DateTime(2026, 12, 7), [s('Seated Row', 50, 8)], done: false),
      ],
    );
    expect(l.lastSetsFor('Seated Row', except: 'c').map(setLabel), ['45 kg × 10']);
    expect(l.bestKg('Seated Row', except: 'c'), 45);
    expect(l.lastSetsFor('Leg Press'), isEmpty);
  });

  test('this week counts days with logged sets, Monday to Sunday', () {
    final now = DateTime(2026, 12, 9); // Wednesday
    final l = Ledger(
      workouts: [
        w('a', 'push', DateTime(2026, 12, 6), [s('Incline DB Press', 20, 10)]), // last Sunday
        w('b', 'pull', DateTime(2026, 12, 7), [s('Lat Pulldown', 50, 10)]),
        w('c', 'legs', DateTime(2026, 12, 8), [s('Leg Press', 100, 12)]),
        w('d', 'upper', DateTime(2026, 12, 9), [], done: false),
      ],
    );
    expect(l.gymDaysThisWeek(now: now), {1, 2});
    expect(l.openWorkout(now: now)?.id, 'd');
  });

  test('workouts survive saving and cloud merge', () {
    final a = w('a', 'push', DateTime(2026, 12, 7), [s('Incline DB Press', 22.5, 8)]);
    final back = Ledger.fromJson(Ledger(workouts: [a]).toJson());
    expect(back.workouts.single.sets.single.kg, 22.5);
    expect(back.workouts.single.finished, isTrue);
    expect(Ledger.fromJson(const Ledger().toJson()..remove('workouts')).workouts, isEmpty);
    final b = w('b', 'pull', DateTime(2026, 12, 8), []);
    expect(mergeLedgers(Ledger(workouts: [a]), Ledger(workouts: [b])).workouts.length, 2);
    expect(hasUserData(Ledger(workouts: [b])), isTrue);
    expect(kgLabel(22.5), '22.5 kg');
    expect(kgLabel(30), '30 kg');
  });
}
