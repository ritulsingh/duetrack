import '../data/models.dart';
import 'gym_game.dart';

/// Estimated one-rep max (Epley): what you could lift once, from a set.
double estimatedMax(double kg, int reps) => reps <= 1 ? kg : kg * (1 + reps / 30);

/// One session of one exercise: its heaviest set and how much you moved.
class ExerciseSession {
  final String workoutId;
  final DateTime date;
  final List<GymSet> sets;

  const ExerciseSession(this.workoutId, this.date, this.sets);

  GymSet get top => sets.reduce((a, b) => b.kg > a.kg || (b.kg == a.kg && b.reps > a.reps) ? b : a);
  double get topKg => top.kg;
  double get bestMax => sets.map((s) => estimatedMax(s.kg, s.reps)).reduce((a, b) => a > b ? a : b);
  double get volume => sets.fold(0.0, (v, s) => v + s.volume);
}

/// An exercise you've logged, for the list of lifts.
class LiftSummary {
  final String exercise;
  final List<ExerciseSession> sessions;

  const LiftSummary(this.exercise, this.sessions);

  ExerciseSession get first => sessions.first;
  ExerciseSession get last => sessions.last;
  double get bestKg => sessions.map((s) => s.topKg).reduce((a, b) => a > b ? a : b);

  /// Change in top weight from the first session to the last.
  double get gainKg => last.topKg - first.topKg;
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Monday of the week [d] falls in.
DateTime weekStart(DateTime d) => _day(d).subtract(Duration(days: d.weekday - 1));

/// What one week of training added up to.
class WeekSummary {
  final DateTime start;
  final int days;
  final int sets;
  final double volume;
  final int bests;
  final int xp;
  final List<String> bestLifts;

  /// The exercise you moved the most weight on.
  final String? topExercise;

  const WeekSummary({
    required this.start,
    required this.days,
    required this.sets,
    required this.volume,
    required this.bests,
    required this.xp,
    required this.bestLifts,
    required this.topExercise,
  });

  DateTime get end => start.add(const Duration(days: 6));
}

extension GymProgress on Ledger {
  /// Every session of [exercise], oldest first.
  List<ExerciseSession> sessionsOf(String exercise) {
    final out = <ExerciseSession>[];
    for (final w in workouts) {
      final s = w.setsFor(exercise);
      if (s.isNotEmpty) out.add(ExerciseSession(w.id, w.date, s));
    }
    return out..sort((a, b) => a.date.compareTo(b.date));
  }

  /// Every exercise you've logged, most recently trained first.
  List<LiftSummary> lifts() {
    final names = {
      for (final w in workouts)
        for (final s in w.sets) s.exercise,
    };
    return [for (final n in names) LiftSummary(n, sessionsOf(n))]..sort((a, b) => b.last.date.compareTo(a.last.date));
  }

  /// The week starting on Monday [start].
  WeekSummary weekSummary(DateTime start) {
    final from = _day(start);
    final to = from.add(const Duration(days: 7));
    bool inWeek(Workout w) => !_day(w.date).isBefore(from) && _day(w.date).isBefore(to);
    final week = workouts.where((w) => inWeek(w) && w.sets.isNotEmpty).toList();

    final before = copyWith(workouts: workouts.where((w) => _day(w.date).isBefore(from)).toList()).gymStats(now: to);
    final through = copyWith(workouts: workouts.where((w) => _day(w.date).isBefore(to)).toList()).gymStats(now: to);
    final bestLifts = <String>[for (final w in week) ...through.bestsByWorkout[w.id] ?? const <String>[]];

    final byExercise = <String, double>{};
    for (final w in week) {
      for (final s in w.sets) {
        byExercise.update(s.exercise, (v) => v + s.volume, ifAbsent: () => s.volume);
      }
    }
    final top = byExercise.entries.fold<MapEntry<String, double>?>(
      null,
      (m, e) => m == null || e.value > m.value ? e : m,
    );
    return WeekSummary(
      start: from,
      days: {for (final w in week) _day(w.date)}.length,
      sets: week.fold(0, (n, w) => n + w.sets.length),
      volume: week.fold(0.0, (v, w) => v + w.volume),
      bests: bestLifts.length,
      xp: through.xp - before.xp,
      bestLifts: bestLifts,
      topExercise: top?.key,
    );
  }

  /// Body check-ins, oldest first.
  List<BodyEntry> get bodyByDate => [...body]..sort((a, b) => a.date.compareTo(b.date));

  /// Check-ins that have [metric], oldest first.
  List<BodyEntry> bodyWith(String metric) => bodyByDate.where((b) => b.value(metric) != null).toList();
}

/// The tape measurements DueTrack tracks, with how to show them.
const bodyMetrics = <(String, String, String)>[
  ('weight', 'Weight', 'kg'),
  ('waist', 'Waist', 'cm'),
  ('chest', 'Chest', 'cm'),
  ('arm', 'Arm', 'cm'),
  ('thigh', 'Thigh', 'cm'),
];

String bodyLabel(String metric) => bodyMetrics.firstWhere((m) => m.$1 == metric).$2;
String bodyUnit(String metric) => bodyMetrics.firstWhere((m) => m.$1 == metric).$3;

/// "72.5", without a needless ".0".
String num1(double v) => v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);
