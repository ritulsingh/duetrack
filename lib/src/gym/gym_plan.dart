import '../data/models.dart';

/// One exercise in the plan: how many sets, the rep range, and a form cue.
class PlanExercise {
  final String name;
  final int minSets;
  final int maxSets;
  final String reps;
  final String cue;

  const PlanExercise(this.name, this.minSets, this.maxSets, this.reps, this.cue);

  String get setsLabel => minSets == maxSets ? '$minSets' : '$minSets–$maxSets';
}

/// One workout day of the plan.
class PlanDay {
  final String id;
  final String name;
  final String focus;
  final List<PlanExercise> exercises;

  const PlanDay(this.id, this.name, this.focus, this.exercises);
}

/// The 5-day plan from Kian Deehan (UpOne Coaching). The days run in a loop:
/// whatever day you go to the gym, you do the next workout, so a missed day
/// never breaks the plan.
const gymTempo = '3:1:2:1';

const gymPlan = [
  PlanDay('push', 'Push', 'Chest · Shoulders · Triceps', [
    PlanExercise(
      'Incline DB Press',
      3,
      4,
      '8–10',
      'Lower slowly to upper chest, elbows slightly tucked, smooth press.',
    ),
    PlanExercise('Chest Press Machine', 3, 3, '10–12', 'Shoulders back, grip slightly wide, squeeze chest at the top.'),
    PlanExercise('Machine Shoulder Press', 3, 3, '8–10', 'Lower to chin height, keep core braced, press with control.'),
    PlanExercise('DB Lateral Raises', 3, 3, '12–15', "Lead with elbows, lift to shoulder height, don't swing."),
    PlanExercise('Cable Triceps Pushdown', 3, 3, '12–15', 'Keep elbows locked in, extend fully, pause at bottom.'),
    PlanExercise('Overhead Rope Extension', 3, 3, '12–15', 'Stretch behind head, extend straight up, keep back still.'),
  ]),
  PlanDay('pull', 'Pull', 'Back · Rear delts · Biceps', [
    PlanExercise('Lat Pulldown', 3, 4, '8–10', 'Pull elbows down to ribs, chest tall, avoid using momentum.'),
    PlanExercise('Chest-Supported Row', 3, 3, '8–10', 'Pull to lower chest, squeeze shoulder blades, stay supported.'),
    PlanExercise('Seated Row', 3, 3, '10–12', 'Sit tall, pull the handle to belly button, control the return.'),
    PlanExercise('Rear Delt Fly', 3, 3, '12–15', 'Move arms wide, feel rear delts, avoid shrugging shoulders.'),
    PlanExercise('Dumbbell Curls', 3, 3, '10–12', 'Keep elbows by your sides, curl slowly, palms up, full squeeze.'),
    PlanExercise('Incline DB Curls', 2, 3, '10–12', 'Let arms stretch fully at bottom, curl slowly, no swinging.'),
  ]),
  PlanDay('legs', 'Legs', 'Quads · Hamstrings · Calves', [
    PlanExercise(
      'Back Squat / Hack Squat',
      3,
      4,
      '6–8',
      'Brace core, squat under control, push through the whole foot.',
    ),
    PlanExercise('Leg Press', 3, 3, '10–12', 'Feet mid-platform, knees to 90°, no locking out.'),
    PlanExercise('Leg Extension', 3, 3, '12–15', 'Lift with quads, pause at top, lower slowly.'),
    PlanExercise('Hamstring Curl', 3, 3, '10–12', 'Keep hips down, curl smoothly, squeeze at bottom.'),
    PlanExercise('Calf Raise', 3, 4, '12–15', 'Full stretch, push through big toe, slow descent.'),
  ]),
  PlanDay('upper', 'Chest · Back · Arms', 'Chest · Back · Biceps · Triceps', [
    PlanExercise('Flat DB Press', 3, 4, '6–8', 'Lower smoothly, elbows tucked, press evenly.'),
    PlanExercise('Cable Chest Fly', 3, 3, '12–15', 'Slight elbow bend, hands meet at chest height.'),
    PlanExercise('Lat Pulldown (Neutral Grip)', 3, 3, '10–12', 'Pull elbows down and forward, chest stays up.'),
    PlanExercise('Seated Row', 3, 3, '10–12', 'Pull to stomach, squeeze mid-back, slow return.'),
    PlanExercise('Cable Bicep Curls', 3, 3, '12–15', 'Keep elbows still, curl smoothly, full squeeze.'),
    PlanExercise('Tricep Dips / Dip Machine', 3, 3, '8–10', 'Lower to 90°, push up under control.'),
  ]),
  PlanDay('shoulders-legs', 'Shoulders + Legs', 'Shoulders · Quads · Hamstrings', [
    PlanExercise('DB Shoulder Press', 3, 4, '6–8', "Lower to chin height, don't lock elbows, stay braced."),
    PlanExercise('Lateral Raises', 3, 3, '12–15', 'Lift to shoulder height, soft elbows, slow lower.'),
    PlanExercise('Front Squat / Hack Squat', 3, 3, '6–8', 'Keep torso upright, drive knees forward comfortably.'),
    PlanExercise('Hamstring Curl', 3, 3, '10–12', 'Curl smoothly, squeeze hard, control the stretch.'),
    PlanExercise('Leg Extension', 3, 3, '12–15', 'Lock quads at top, pause, lower slowly.'),
  ]),
];

/// How many days a week you aim to train.
const gymWeeklyTarget = 6;

PlanDay planDay(String id) => gymPlan.firstWhere((d) => d.id == id, orElse: () => gymPlan.first);

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

extension GymLedger on Ledger {
  /// Workouts, newest first.
  List<Workout> get workoutsByDate => [...workouts]..sort((a, b) => b.date.compareTo(a.date));

  Workout? get lastWorkout => workouts.isEmpty ? null : workoutsByDate.first;

  /// A workout from today that hasn't been finished yet.
  Workout? openWorkout({DateTime? now}) {
    final today = _day(now ?? DateTime.now());
    return workoutsByDate.where((w) => !w.finished && _day(w.date) == today).firstOrNull;
  }

  /// The workout that comes next in the loop. A workout opened but left
  /// empty doesn't move the loop on.
  PlanDay nextDay() {
    final last = workoutsByDate.where((w) => w.sets.isNotEmpty || w.finished).firstOrNull;
    if (last == null) return gymPlan.first;
    final i = gymPlan.indexWhere((d) => d.id == last.day);
    return gymPlan[(i + 1) % gymPlan.length];
  }

  /// Finished workout today, if any.
  Workout? doneToday({DateTime? now}) {
    final today = _day(now ?? DateTime.now());
    return workoutsByDate.where((w) => w.finished && _day(w.date) == today).firstOrNull;
  }

  /// The sets of [exercise] from the most recent other workout that had it.
  List<GymSet> lastSetsFor(String exercise, {String? except}) {
    for (final w in workoutsByDate) {
      if (w.id == except) continue;
      final s = w.setsFor(exercise);
      if (s.isNotEmpty) return s;
    }
    return const [];
  }

  /// Heaviest weight ever lifted for [exercise], leaving out one workout.
  double? bestKg(String exercise, {String? except}) {
    double? best;
    for (final w in workouts) {
      if (w.id == except) continue;
      for (final s in w.setsFor(exercise)) {
        if (best == null || s.kg > best) best = s.kg;
      }
    }
    return best;
  }

  /// Days this week (Monday to Sunday) with a workout, as weekday numbers.
  Set<int> gymDaysThisWeek({DateTime? now}) {
    final today = _day(now ?? DateTime.now());
    final monday = today.subtract(Duration(days: today.weekday - 1));
    return {
      for (final w in workouts)
        if (w.sets.isNotEmpty && !_day(w.date).isBefore(monday) && _day(w.date).difference(monday).inDays < 7)
          w.date.weekday,
    };
  }
}

/// "30 kg × 10", without a needless ".0".
String setLabel(GymSet s) => '${kgLabel(s.kg)} × ${s.reps}';

String kgLabel(double kg) => '${kg == kg.roundToDouble() ? kg.toInt() : kg} kg';
