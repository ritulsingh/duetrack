import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../../gym/exercise_guides.dart';
import '../../gym/gym_game.dart';
import '../../gym/gym_plan.dart';
import '../widgets/profile_button.dart';
import '../widgets/common.dart';
import '../widgets/intake_card.dart';
import 'gym_progress_screen.dart';
import '../widgets/motion.dart';
import '../widgets/tip.dart';

/// The theme makes buttons full width; these sit inside rows.
final _rowButton = ButtonStyle(minimumSize: WidgetStateProperty.all(const Size(0, 44)));

/// Opens today's unfinished workout, or starts [day] (the next one by default).
Future<void> startGym(BuildContext context, WidgetRef ref, Ledger ledger, [PlanDay? day]) async {
  final open = ledger.openWorkout();
  if (open != null && (day == null || open.day == day.id)) {
    context.push('/gym/workout/${open.id}');
    return;
  }
  final w = await ref.read(ledgerProvider.notifier).startWorkout((day ?? ledger.nextDay()).id);
  if (context.mounted) context.push('/gym/workout/${w.id}');
}

/// Picks a day in the past (or today) for a workout.
Future<DateTime?> _pickGymDate(BuildContext context, DateTime initial) {
  final today = DateUtils.dateOnly(DateTime.now());
  return showDatePicker(
    context: context,
    initialDate: initial.isAfter(today) ? today : initial,
    firstDate: today.subtract(const Duration(days: 365)),
    lastDate: today,
    helpText: 'Which day did you train?',
  );
}

/// Logs a workout you did on an earlier day: pick the date, then the workout.
Future<void> logPastWorkout(BuildContext context, WidgetRef ref, Ledger ledger) async {
  final today = DateUtils.dateOnly(DateTime.now());
  final date = await _pickGymDate(context, today.subtract(const Duration(days: 1)));
  if (date == null || !context.mounted) return;
  final next = ledger.nextDay();
  final day = await showDialog<PlanDay>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text('Workout on ${DateFormat('EEE, d MMM').format(date)}'),
      children: [
        for (final d in gymPlan)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, d),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                      Text(d.focus, style: TextStyle(fontSize: 13, color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                if (d.id == next.id) const Text('Next'),
              ],
            ),
          ),
      ],
    ),
  );
  if (day == null || !context.mounted) return;
  if (DateUtils.isSameDay(date, today)) return startGym(context, ref, ledger, day);
  final w = await ref
      .read(ledgerProvider.notifier)
      .startWorkout(day.id, now: DateTime(date.year, date.month, date.day, 12));
  if (context.mounted) context.push('/gym/workout/${w.id}');
}

/// Monday to Sunday, a dot for each day trained.
class _WeekDots extends StatelessWidget {
  final Set<int> done;
  const _WeekDots(this.done);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final today = DateTime.now().weekday;
    return Row(
      children: [
        for (var d = 1; d <= 7; d++)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Column(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done.contains(d) ? c.primary : c.surfaceContainerHighest,
                    border: d == today ? Border.all(color: c.primary, width: 2) : null,
                  ),
                  child: done.contains(d) ? Icon(Icons.check_rounded, size: 14, color: c.onPrimary) : null,
                ),
                const SizedBox(height: 3),
                Text('MTWTFSS'[d - 1], style: TextStyle(fontSize: 11, color: c.onSurfaceVariant)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Level, XP to the next level, and the streak.
class _LevelBar extends StatelessWidget {
  final GymStats stats;
  final bool big;
  const _LevelBar(this.stats, {this.big = false});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final s = stats;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(99)),
              child: Text(
                'Lv ${s.level}',
                style: TextStyle(color: c.onPrimary, fontWeight: FontWeight.w800, fontSize: big ? 15 : 13),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              s.title,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: big ? 18 : 14),
            ),
            const Spacer(),
            Icon(
              Icons.local_fire_department_rounded,
              size: big ? 24 : 20,
              color: s.streak > 0 ? Colors.deepOrange : c.outline,
            ),
            const SizedBox(width: 2),
            Text(
              s.streak == 1 ? '1 day' : '${s.streak} days',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: big ? 16 : 13),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: s.levelProgress),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: big ? 10 : 6),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${s.xpIntoLevel} / ${s.xpLevelSize} XP to level ${s.level + 1}',
          style: TextStyle(fontSize: 12, color: c.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// The gym card on Home: what's next, and how the week is going.
class GymHomeSection extends ConsumerWidget {
  final Ledger ledger;
  const GymHomeSection({super.key, required this.ledger});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final open = ledger.openWorkout();
    final done = ledger.doneToday();
    final next = open != null ? planDay(open.day) : ledger.nextDay();
    final week = ledger.gymDaysThisWeek();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Gym',
          trailing: TextButton(
            onPressed: () => context.go('/gym'),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            child: const Text('History'),
          ),
        ),
        Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => context.go('/gym'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              done != null
                                  ? 'Done today: ${planDay(done.day).name}'
                                  : (open != null ? 'In progress' : 'Next workout'),
                              style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              done != null ? 'Next: ${next.name}' : next.name,
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '${next.focus} · ${next.exercises.length}\u00A0exercises',
                              style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      if (done == null)
                        FilledButton.icon(
                          style: _rowButton,
                          onPressed: () => startGym(context, ref, ledger),
                          icon: Icon(open != null ? Icons.play_arrow_rounded : Icons.fitness_center_rounded),
                          label: Text(open != null ? 'Continue' : 'Start'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _WeekDots(week),
                      const Spacer(),
                      Text('${week.length} of $gymWeeklyTarget', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _LevelBar(ledger.gymStats()),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The plan, this week, and every workout so far.
class GymScreen extends ConsumerWidget {
  const GymScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gym'),
        actions: [
          IconButton(
            tooltip: 'Gym reminders',
            onPressed: () => showGymReminders(context),
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const ProfileButton(),
        ],
      ),
      body: LedgerView(
        builder: (context, ledger) {
          final next = ledger.nextDay();
          final open = ledger.openWorkout();
          final history = ledger.workoutsByDate.where((w) => w.sets.isNotEmpty || w.finished).toList();
          final week = ledger.gymDaysThisWeek();
          final stats = ledger.gymStats();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 170),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _LevelBar(stats, big: true),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          _Stat('${stats.workouts}', 'workouts'),
                          _Stat('${stats.bests}', 'new bests'),
                          _Stat('${stats.bestStreak}', 'best streak'),
                          _Stat(_tonnes(stats.volume), 'moved'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const IntakeCard(),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('This week', style: TextStyle(color: c.onSurfaceVariant)),
                      const SizedBox(height: 2),
                      Text(
                        '${week.length} of $gymWeeklyTarget workouts',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 12),
                      _WeekDots(week),
                    ],
                  ),
                ),
              ),
              SectionHeader(open != null ? 'In progress' : 'Pick a workout'),
              Text(
                'The 5 workouts run in a loop. The next one is marked, but you can do any of them.',
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
              ),
              const SizedBox(height: 10),
              for (final (i, d) in gymPlan.indexed)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  color: d.id == (open?.day ?? next.id) ? c.primaryContainer : null,
                  child: ListTile(
                    leading: CircleAvatar(child: Text('${i + 1}')),
                    title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${d.focus} · ${d.exercises.length}\u00A0exercises'),
                    trailing: d.id == open?.day
                        ? const Text('Continue')
                        : (d.id == next.id && open == null ? const Text('Next') : const Icon(Icons.chevron_right)),
                    onTap: () => startGym(context, ref, ledger, d),
                  ),
                ),
              const SizedBox(height: 4),
              OutlinedButton.icon(
                onPressed: () => logPastWorkout(context, ref, ledger),
                icon: const Icon(Icons.history_rounded),
                label: const Text('Log a past day'),
              ),
              GymProgressSection(ledger: ledger),
              SectionHeader('Badges · ${stats.unlocked.length} of ${gymBadges.length}'),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final b in gymBadges) _BadgeTile(b, stats)]),
              const SectionHeader('History'),
              if (history.isEmpty)
                const EmptyState(
                  icon: Icons.fitness_center_rounded,
                  title: 'No workouts yet',
                  message: 'Start one above. Every set you log shows up here.',
                )
              else
                for (final w in history)
                  Card(
                    child: ListTile(
                      title: Text(planDay(w.day).name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        '${DateFormat('EEE, d MMM').format(w.date)} · ${w.sets.length} sets'
                        '${w.volume > 0 ? ' · ${NumberFormat.decimalPattern('en_IN').format(w.volume.round())} kg moved' : ''}'
                        '${w.finished ? '' : ' · not finished'}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/gym/workout/${w.id}'),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

String _tonnes(double kg) => kg >= 1000 ? '${(kg / 1000).toStringAsFixed(kg >= 10000 ? 0 : 1)} t' : '${kg.round()} kg';

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  const _Stat(this.value, this.label);

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    ),
  );
}

/// One badge: bright when unlocked, faded with progress when not.
class _BadgeTile extends StatelessWidget {
  final GymBadge badge;
  final GymStats stats;
  const _BadgeTile(this.badge, this.stats);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final on = badge.unlocked(stats);
    final (now, goal) = badge.progress(stats);
    final width = (MediaQuery.sizeOf(context).width - 32 - 16) / 3;
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        color: on ? c.primaryContainer : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  on
                      ? '${badge.name}: unlocked'
                      : '${badge.name}: ${badge.how}. You\'re at ${_short(now)} of ${_short(goal)}.',
                ),
              ),
            ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
            child: Column(
              children: [
                Icon(badge.icon, size: 30, color: on ? c.primary : c.outline.withValues(alpha: .5)),
                const SizedBox(height: 6),
                Text(
                  badge.name,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: on ? c.onPrimaryContainer : c.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                if (on)
                  Icon(Icons.check_circle_rounded, size: 14, color: c.primary)
                else
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(value: (now / goal).clamp(0, 1).toDouble(), minHeight: 4),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _short(num n) => n >= 1000 ? NumberFormat.decimalPattern('en_IN').format(n.round()) : '${n.round()}';

/// How to do an exercise, with a link to watch it.
Future<void> showExerciseGuide(BuildContext context, PlanExercise e) {
  final g = guideFor(e.name);
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final c = Theme.of(context).colorScheme;
      Widget heading(String t) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Text(
          t,
          style: TextStyle(fontWeight: FontWeight.w700, color: c.primary),
        ),
      );
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: .75,
        maxChildSize: .95,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
          children: [
            Text(e.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('${e.setsLabel} sets × ${e.reps} reps · tempo $gymTempo', style: TextStyle(color: c.onSurfaceVariant)),
            if (g != null) ...[
              heading('Works'),
              Text(g.muscles),
              heading('Set up'),
              Text(g.setup),
              heading('How to do it'),
              for (final (i, step) in g.steps.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 11,
                        child: Text('${i + 1}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(step)),
                    ],
                  ),
                ),
            ],
            heading("Coach's cue"),
            Text(e.cue),
            if (g != null) ...[
              heading('Avoid'),
              for (final m in g.mistakes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.close_rounded, size: 18, color: c.error),
                      const SizedBox(width: 8),
                      Expanded(child: Text(m)),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              if (muscleWikiUrl(e.name) case final url?) ...[
                FilledButton.icon(
                  onPressed: () => launchUrl(url, mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.play_circle_outline_rounded),
                  label: const Text('Watch on MuscleWiki'),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                onPressed: () => launchUrl(g.videoUrl, mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.smart_display_outlined),
                label: const Text('More videos on YouTube'),
              ),
            ],
          ],
        ),
      );
    },
  );
}

/// What the workout earned: XP, new bests, level ups and badges.
Future<void> _showReward(BuildContext context, WorkoutReward r) {
  final c = Theme.of(context).colorScheme;
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(r.levelUp ? Icons.military_tech_rounded : Icons.emoji_events_rounded, size: 40, color: c.primary),
      title: Text(r.levelUp ? 'Level ${r.level}: ${r.title}!' : 'Workout done'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<int>(
            tween: IntTween(begin: 0, end: r.xp),
            duration: const Duration(milliseconds: 900),
            builder: (_, v, _) => Text(
              '+$v XP',
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: c.primary),
            ),
          ),
          if (r.streak > 1) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.local_fire_department_rounded, color: Colors.deepOrange),
                Text(' ${r.streak}-day streak', style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ],
          if (r.bests.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              r.bests.length == 1
                  ? 'New best on ${r.bests.single}'
                  : '${r.bests.length} new bests: ${r.bests.join(', ')}',
              textAlign: TextAlign.center,
            ),
          ],
          for (final b in r.newBadges) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(b.icon, color: c.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text('Badge unlocked: ${b.name}', style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ],
        ],
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Nice'))],
    ),
  );
}

/// Logging a workout: every exercise of the day, with last time's numbers
/// filled in so beating them is one tap.
class WorkoutScreen extends ConsumerWidget {
  final String id;
  const WorkoutScreen({super.key, required this.id});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LedgerView(
      builder: (context, ledger) {
        final w = ledger.workouts.where((x) => x.id == id).firstOrNull;
        if (w == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(icon: Icons.fitness_center_rounded, title: 'Workout not found'),
          );
        }
        final day = planDay(w.day);
        final c = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(day.name),
                Text(
                  '${DateFormat('EEE, d MMM').format(w.date)} · tempo $gymTempo',
                  style: TextStyle(fontSize: 13, color: c.onSurfaceVariant, fontWeight: FontWeight.w500),
                ),
              ],
            ),
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'delete' && await _confirmDelete(context)) {
                    await ref.read(ledgerProvider.notifier).deleteWorkout(w.id);
                    if (context.mounted) context.pop();
                  }
                  if (v == 'date' && context.mounted) {
                    final d = await _pickGymDate(context, w.date);
                    if (d != null && !DateUtils.isSameDay(d, w.date)) {
                      await ref
                          .read(ledgerProvider.notifier)
                          .saveWorkout(w.copyWith(date: DateTime(d.year, d.month, d.day, w.date.hour, w.date.minute)));
                    }
                  }
                  if (v == 'reopen') {
                    await ref.read(ledgerProvider.notifier).saveWorkout(w.copyWith(clearFinished: true));
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'date', child: Text('Change date')),
                  if (w.finished) const PopupMenuItem(value: 'reopen', child: Text('Mark not finished')),
                  const PopupMenuItem(value: 'delete', child: Text('Delete workout')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
            children: [
              const Tip(
                'gym-tempo',
                'Every rep: 3 s down, 1 s pause, 2 s up, 1 s pause. Before each main lift, do 1–2 light warm-up '
                    'sets at 60–75% of your working weight. Only log your working sets.',
                icon: Icons.timer_outlined,
              ),
              for (final (i, e) in day.exercises.indexed)
                FadeSlideIn(
                  index: i,
                  child: _ExerciseCard(key: ValueKey('${w.id}-${e.name}'), workout: w, exercise: e, ledger: ledger),
                ),
            ],
          ),
          floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
          // Hidden while typing so it never covers the fields.
          floatingActionButton: w.finished || MediaQuery.viewInsetsOf(context).bottom > 0
              ? null
              : FloatingActionButton.extended(
                  heroTag: null,
                  onPressed: () async {
                    final n = ref.read(ledgerProvider.notifier);
                    if (w.sets.isEmpty) {
                      await n.deleteWorkout(w.id);
                    } else {
                      final finished = w.copyWith(finishedAt: DateTime.now());
                      final others = ledger.workouts.where((x) => x.id != w.id).toList();
                      final reward = WorkoutReward.between(
                        ledger.copyWith(workouts: others).gymStats(),
                        ledger.copyWith(workouts: [...others, finished]).gymStats(),
                        w.id,
                      );
                      await n.saveWorkout(finished);
                      HapticFeedback.heavyImpact();
                      if (context.mounted) await showPaidBurst(context, 'Workout done');
                      if (context.mounted) await _showReward(context, reward);
                    }
                    if (context.mounted) context.pop();
                  },
                  icon: const Icon(Icons.flag_rounded),
                  label: Text(w.sets.isEmpty ? 'Cancel workout' : 'Finish workout'),
                ),
        );
      },
    );
  }

  Future<bool> _confirmDelete(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete this workout?'),
          content: const Text('All its sets will be removed.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
          ],
        ),
      ) ??
      false;
}

class _ExerciseCard extends ConsumerStatefulWidget {
  final Workout workout;
  final PlanExercise exercise;
  final Ledger ledger;
  const _ExerciseCard({super.key, required this.workout, required this.exercise, required this.ledger});

  @override
  ConsumerState<_ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends ConsumerState<_ExerciseCard> {
  final _kg = TextEditingController();
  final _reps = TextEditingController();

  List<GymSet> get _done => widget.workout.setsFor(widget.exercise.name);
  List<GymSet> get _last => widget.ledger.lastSetsFor(widget.exercise.name, except: widget.workout.id);

  @override
  void initState() {
    super.initState();
    _suggest();
  }

  /// Fills in the next set: the same set from last time, or else the set just done.
  void _suggest() {
    final n = _done.length;
    final s = n < _last.length ? _last[n] : (_done.isNotEmpty ? _done.last : (_last.isNotEmpty ? _last.last : null));
    _kg.text = s == null ? '' : kgLabel(s.kg).replaceAll(' kg', '');
    _reps.text = s == null ? '' : '${s.reps}';
  }

  @override
  void dispose() {
    _kg.dispose();
    _reps.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final kg = double.tryParse(_kg.text.replaceAll(',', '.').trim());
    final reps = int.tryParse(_reps.text.trim());
    if (kg == null || reps == null || reps <= 0 || kg < 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter the weight and the reps')));
      return;
    }
    final best = widget.ledger.bestKg(widget.exercise.name, except: widget.workout.id);
    final doneBest = _done.fold<double>(0, (m, s) => s.kg > m ? s.kg : m);
    HapticFeedback.mediumImpact();
    await ref
        .read(ledgerProvider.notifier)
        .logSet(widget.workout.id, GymSet(exercise: widget.exercise.name, kg: kg, reps: reps));
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    if (best != null && kg > best && kg > doneBest) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('New best on ${widget.exercise.name}: ${kgLabel(kg)}'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  void didUpdateWidget(covariant _ExerciseCard old) {
    super.didUpdateWidget(old);
    if (old.workout.setsFor(widget.exercise.name).length != _done.length) _suggest();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final e = widget.exercise;
    final done = _done;
    final last = _last;
    final target = done.length >= e.maxSets;
    final editable = !widget.workout.finished;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(e.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                TextButton.icon(
                  onPressed: () => showExerciseGuide(context, e),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  icon: const Icon(Icons.help_outline_rounded, size: 18),
                  label: const Text('How to'),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (done.length >= e.minSets ? c.primary : c.outline).withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '${done.length}/${e.setsLabel} sets',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: done.length >= e.minSets ? c.primary : c.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${e.setsLabel} × ${e.reps} reps · ${e.cue}',
              style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
            ),
            if (last.isNotEmpty) ...[
              const SizedBox(height: 4),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => openLift(context, e.name),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Last time: ${last.map(setLabel).join(', ')}',
                          style: TextStyle(fontSize: 13, color: c.primary, fontWeight: FontWeight.w500),
                        ),
                      ),
                      Icon(Icons.show_chart_rounded, size: 18, color: c.primary),
                    ],
                  ),
                ),
              ),
            ],
            if (done.isNotEmpty) const SizedBox(height: 6),
            for (final (i, s) in done.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Icon(Icons.check_circle_rounded, size: 18, color: c.primary),
                    const SizedBox(width: 8),
                    Text('Set ${i + 1}', style: TextStyle(color: c.onSurfaceVariant)),
                    const SizedBox(width: 12),
                    Text(setLabel(s), style: const TextStyle(fontWeight: FontWeight.w600)),
                    const Spacer(),
                    if (editable)
                      IconButton(
                        tooltip: 'Remove set',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => ref
                            .read(ledgerProvider.notifier)
                            .removeSet(widget.workout.id, widget.workout.sets.indexOf(s)),
                      ),
                  ],
                ),
              ),
            if (editable) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _kg,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(labelText: 'kg', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _reps,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _add(),
                      decoration: InputDecoration(labelText: 'reps', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  target
                      ? OutlinedButton(style: _rowButton, onPressed: _add, child: const Text('+ Extra'))
                      : FilledButton.icon(
                          style: _rowButton,
                          onPressed: _add,
                          icon: const Icon(Icons.check_rounded),
                          label: Text('Set ${done.length + 1}'),
                        ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
