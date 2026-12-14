import 'package:flutter/material.dart';

import '../data/models.dart';
import 'gym_plan.dart';

/// XP for each logged set.
const xpPerSet = 10;

/// XP for finishing a workout.
const xpPerWorkout = 50;

/// XP for beating your heaviest weight on an exercise (once per exercise per workout).
const xpPerBest = 25;

/// XP for a week with [gymWeeklyTarget] training days.
const xpPerFullWeek = 150;

/// Total XP needed to reach [level]: 0, 250, 750, 1500, 2500, …
int xpForLevel(int level) => 250 * level * (level - 1) ~/ 2;

int levelForXp(int xp) {
  var l = 1;
  while (xpForLevel(l + 1) <= xp) {
    l++;
  }
  return l;
}

String levelTitle(int level) => switch (level) {
  >= 20 => 'Legend',
  >= 16 => 'Machine',
  >= 12 => 'Beast',
  >= 8 => 'Iron Mind',
  >= 5 => 'Grinder',
  >= 3 => 'Regular',
  _ => 'Rookie',
};

/// A trophy you unlock once.
class GymBadge {
  final String id;
  final String name;
  final String how;
  final IconData icon;

  /// How far along you are, as (now, goal).
  final (num, num) Function(GymStats s) progress;

  const GymBadge(this.id, this.name, this.how, this.icon, this.progress);

  bool unlocked(GymStats s) {
    final (now, goal) = progress(s);
    return now >= goal;
  }
}

final gymBadges = <GymBadge>[
  GymBadge('first', 'First step', 'Finish your first workout', Icons.flag_rounded, (s) => (s.workouts, 1)),
  GymBadge('loop', 'Full loop', 'Do all 5 workouts of the plan', Icons.loop_rounded, (s) => (s.planDaysDone, 5)),
  GymBadge('ten', 'Regular', 'Finish 10 workouts', Icons.event_repeat_rounded, (s) => (s.workouts, 10)),
  GymBadge(
    'week',
    'Full week',
    'Train $gymWeeklyTarget days in one week',
    Icons.calendar_month_rounded,
    (s) => (s.bestWeek, gymWeeklyTarget),
  ),
  GymBadge('streak7', 'On fire', 'Reach a 7-day streak', Icons.local_fire_department_rounded, (s) => (s.bestStreak, 7)),
  GymBadge('pr5', 'Getting stronger', 'Set 5 new bests', Icons.trending_up_rounded, (s) => (s.bests, 5)),
  GymBadge('ton', '10 tonnes', 'Move 10,000 kg in total', Icons.fitness_center_rounded, (s) => (s.volume, 10000)),
  GymBadge('fifty', 'Committed', 'Finish 50 workouts', Icons.military_tech_rounded, (s) => (s.workouts, 50)),
  GymBadge('streak30', 'Unstoppable', 'Reach a 30-day streak', Icons.whatshot_rounded, (s) => (s.bestStreak, 30)),
  GymBadge('pr25', 'PR hunter', 'Set 25 new bests', Icons.emoji_events_rounded, (s) => (s.bests, 25)),
  GymBadge('fullweeks4', 'A month strong', '4 full weeks', Icons.workspace_premium_rounded, (s) => (s.fullWeeks, 4)),
  GymBadge('hundred', 'Century', 'Finish 100 workouts', Icons.stars_rounded, (s) => (s.workouts, 100)),
  GymBadge('mega', '100 tonnes', 'Move 100,000 kg in total', Icons.diamond_rounded, (s) => (s.volume, 100000)),
];

/// Everything the game shows, worked out from the logged workouts.
class GymStats {
  final int xp;
  final int workouts;
  final int sets;
  final double volume;
  final int bests;
  final int fullWeeks;
  final int bestWeek;
  final int streak;
  final int bestStreak;
  final int planDaysDone;

  /// New bests per workout id.
  final Map<String, List<String>> bestsByWorkout;

  const GymStats({
    required this.xp,
    required this.workouts,
    required this.sets,
    required this.volume,
    required this.bests,
    required this.fullWeeks,
    required this.bestWeek,
    required this.streak,
    required this.bestStreak,
    required this.planDaysDone,
    required this.bestsByWorkout,
  });

  int get level => levelForXp(xp);
  String get title => levelTitle(level);
  int get xpIntoLevel => xp - xpForLevel(level);
  int get xpLevelSize => xpForLevel(level + 1) - xpForLevel(level);
  double get levelProgress => xpIntoLevel / xpLevelSize;

  List<GymBadge> get unlocked => [
    for (final b in gymBadges)
      if (b.unlocked(this)) b,
  ];
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime _monday(DateTime d) => _day(d).subtract(Duration(days: d.weekday - 1));

extension GymGame on Ledger {
  GymStats gymStats({DateTime? now}) {
    final today = _day(now ?? DateTime.now());
    final list = workouts.where((w) => w.sets.isNotEmpty).toList()
      ..sort((a, b) {
        final c = a.date.compareTo(b.date);
        return c != 0 ? c : a.id.compareTo(b.id);
      });

    var xp = 0;
    var sets = 0;
    var done = 0;
    var volume = 0.0;
    final best = <String, double>{};
    final bestsByWorkout = <String, List<String>>{};
    final planDays = <String>{};
    for (final w in list) {
      sets += w.sets.length;
      volume += w.volume;
      xp += w.sets.length * xpPerSet;
      if (w.finished) {
        done++;
        xp += xpPerWorkout;
        planDays.add(w.day);
      }
      final top = <String, double>{};
      for (final s in w.sets) {
        if (s.kg > (top[s.exercise] ?? -1)) top[s.exercise] = s.kg;
      }
      for (final MapEntry(key: ex, value: kg) in top.entries) {
        final before = best[ex];
        if (before != null && kg > before) (bestsByWorkout[w.id] ??= []).add(ex);
        if (before == null || kg > before) best[ex] = kg;
      }
    }
    final bests = bestsByWorkout.values.fold(0, (n, l) => n + l.length);
    xp += bests * xpPerBest;

    // Weeks: training days per Monday.
    final days = {for (final w in list) _day(w.date)}.toList()..sort();
    final perWeek = <DateTime, int>{};
    for (final d in days) {
      perWeek.update(_monday(d), (n) => n + 1, ifAbsent: () => 1);
    }
    final fullWeeks = perWeek.values.where((n) => n >= gymWeeklyTarget).length;
    xp += fullWeeks * xpPerFullWeek;
    final bestWeek = perWeek.values.fold(0, (m, n) => n > m ? n : m);

    // Streak: training days in a row, where one rest day between them is fine.
    var run = 0;
    var bestStreak = 0;
    DateTime? prev;
    for (final d in days) {
      run = prev != null && d.difference(prev).inDays <= 2 ? run + 1 : 1;
      if (run > bestStreak) bestStreak = run;
      prev = d;
    }
    final alive = prev != null && today.difference(prev).inDays <= 2;

    return GymStats(
      xp: xp,
      workouts: done,
      sets: sets,
      volume: volume,
      bests: bests,
      fullWeeks: fullWeeks,
      bestWeek: bestWeek,
      streak: alive ? run : 0,
      bestStreak: bestStreak,
      planDaysDone: planDays.length,
      bestsByWorkout: bestsByWorkout,
    );
  }
}

/// What one workout earned: shown when you finish it.
class WorkoutReward {
  final int xp;
  final List<String> bests;
  final bool levelUp;
  final int level;
  final String title;
  final List<GymBadge> newBadges;
  final int streak;

  const WorkoutReward({
    required this.xp,
    required this.bests,
    required this.levelUp,
    required this.level,
    required this.title,
    required this.newBadges,
    required this.streak,
  });

  static WorkoutReward between(GymStats before, GymStats after, String workoutId) {
    final had = {for (final b in before.unlocked) b.id};
    return WorkoutReward(
      xp: after.xp - before.xp,
      bests: after.bestsByWorkout[workoutId] ?? const [],
      levelUp: after.level > before.level,
      level: after.level,
      title: after.title,
      newBadges: [
        for (final b in after.unlocked)
          if (!had.contains(b.id)) b,
      ],
      streak: after.streak,
    );
  }
}
