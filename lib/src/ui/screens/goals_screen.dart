import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/celebrate.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/sheet_style.dart';

Color _goalColor(int i) => chartPalette[(i + 3) % chartPalette.length];

String _plan(Goal g, DateTime now) {
  if (g.reached) return 'Reached!';
  final per = g.perMonth(now);
  if (per == null) return '${money(g.left)} to go';
  return '${money(per)}/month to reach by ${DateFormat("MMM ''yy").format(g.deadline!)}';
}

/// All savings goals, with a button to add one.
class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Savings goals')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => editGoal(context),
        icon: const Icon(Icons.add),
        label: const Text('New goal'),
      ),
      body: LedgerView(
        builder: (context, ledger) {
          final goals = ledger.goals;
          if (goals.isEmpty) {
            return const EmptyState(
              icon: Icons.savings_outlined,
              title: 'Saving for something?',
              message: 'Add a goal, like "Laptop, ₹60,000 by June", and see what to put aside each month.',
            );
          }
          final saved = goals.fold(0.0, (s, g) => s + g.saved);
          final target = goals.fold(0.0, (s, g) => s + g.target);
          final now = DateTime.now();
          final monthly = goals.fold(0.0, (s, g) => s + (g.perMonth(now) ?? 0));
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Saved so far',
                              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
                            ),
                            Text(
                              money(saved),
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 26, fontFeatures: tabular),
                            ),
                            Text(
                              'of ${money(target)}${monthly > 0 ? ' · ${money(monthly)}/month to stay on track' : ''}',
                              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      ProgressRing(
                        value: target == 0 ? 0 : saved / target,
                        size: 64,
                        stroke: 7,
                        color: Theme.of(context).colorScheme.primary,
                        track: Theme.of(context).colorScheme.primary.withValues(alpha: .14),
                        child: Text(
                          '${target == 0 ? 0 : (saved / target * 100).round()}%',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (final (i, g) in goals.indexed)
                FadeSlideIn(
                  index: i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GoalCard(goal: g, color: _goalColor(i)),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// One goal: ring, name, amounts and the monthly plan. Tap to add money.
class GoalCard extends StatelessWidget {
  final Goal goal;
  final Color color;
  final bool compact;
  const GoalCard({super.key, required this.goal, required this.color, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final g = goal;
    final body = Padding(
      padding: EdgeInsets.all(compact ? 12 : 16),
      child: Row(
        children: [
          ProgressRing(
            value: g.progress,
            size: compact ? 44 : 56,
            stroke: compact ? 5 : 6,
            color: color,
            track: color.withValues(alpha: .16),
            child: g.reached
                ? Icon(Icons.check_rounded, color: color, size: compact ? 20 : 24)
                : Text(
                    '${(g.progress * 100).round()}',
                    style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: compact ? 12 : 14),
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  g.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                Text('${money(g.saved)} of ${money(g.target)}', style: TextStyle(fontFeatures: tabular, fontSize: 13)),
                Text(
                  _plan(g, DateTime.now()),
                  style: TextStyle(
                    color: g.reached ? color : c.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: g.reached ? FontWeight.w700 : null,
                  ),
                ),
              ],
            ),
          ),
          if (!compact)
            IconButton.filledTonal(
              tooltip: 'Add money',
              onPressed: () => moveMoney(context, g),
              icon: const Icon(Icons.add_rounded),
            ),
        ],
      ),
    );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: () => goalActions(context, g), child: body),
    );
  }
}

/// Add money, take some out, edit or delete.
Future<void> goalActions(BuildContext context, Goal g) => showModalBottomSheet(
  context: context,
  useRootNavigator: true,
  builder: (c) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          title: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          subtitle: Text('${money(g.saved)} of ${money(g.target)}'),
        ),
        ListTile(
          leading: const Icon(Icons.add_circle_outline),
          title: const Text('Add money'),
          onTap: () {
            Navigator.pop(c);
            moveMoney(context, g);
          },
        ),
        ListTile(
          leading: const Icon(Icons.remove_circle_outline),
          title: const Text('Take money out'),
          onTap: () {
            Navigator.pop(c);
            moveMoney(context, g, out: true);
          },
        ),
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: const Text('Edit goal'),
          onTap: () {
            Navigator.pop(c);
            editGoal(context, goal: g);
          },
        ),
        Consumer(
          builder: (context, ref, _) => ListTile(
            leading: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
            title: Text('Delete goal', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: c,
                builder: (d) => AlertDialog(
                  title: Text('Delete "${g.name}"?'),
                  content: const Text('The goal and what you saved towards it are removed from DueTrack.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
                    TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete')),
                  ],
                ),
              );
              if (ok == true) {
                await ref.read(ledgerProvider.notifier).deleteGoal(g.id);
                if (c.mounted) Navigator.pop(c);
              }
            },
          ),
        ),
      ],
    ),
  ),
);

/// Asks for an amount and adds it to (or takes it from) the goal. Celebrates
/// when the goal is reached.
Future<void> moveMoney(BuildContext context, Goal g, {bool out = false}) async {
  final ctrl = TextEditingController(
    text: !out && g.perMonth(DateTime.now()) != null ? g.perMonth(DateTime.now())!.ceil().toString() : '',
  );
  final v = await showDialog<double>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(out ? 'Take out of ${g.name}' : 'Add to ${g.name}'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(prefixText: '₹ '),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(d, double.tryParse(ctrl.text.replaceAll(',', ''))),
          child: Text(out ? 'Take out' : 'Add'),
        ),
      ],
    ),
  );
  if (v == null || v <= 0 || !context.mounted) return;
  final ref = ProviderScope.containerOf(context, listen: false);
  final before = g.reached;
  final after = await ref.read(ledgerProvider.notifier).addToGoal(g.id, out ? -v : v);
  HapticFeedback.lightImpact();
  if (after != null && !before && after.reached && context.mounted) {
    showCelebration(
      context,
      title: 'You reached ${g.name}!',
      message: '${money(after.saved)} saved. Time to enjoy it.',
      icon: Icons.savings_rounded,
    );
  }
}

/// New goal, or edit [goal].
Future<void> editGoal(BuildContext context, {Goal? goal}) => showModalBottomSheet(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  builder: (_) => _GoalForm(goal: goal),
);

class _GoalForm extends ConsumerStatefulWidget {
  final Goal? goal;
  const _GoalForm({this.goal});

  @override
  ConsumerState<_GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends ConsumerState<_GoalForm> {
  late final _name = TextEditingController(text: widget.goal?.name);
  late final _target = TextEditingController(text: widget.goal == null ? '' : widget.goal!.target.round().toString());
  late final _saved = TextEditingController(text: widget.goal == null ? '' : widget.goal!.saved.round().toString());
  late DateTime? _by = widget.goal?.deadline;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _saved.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final target = double.tryParse(_target.text.replaceAll(',', ''));
    final saved = double.tryParse(_saved.text.replaceAll(',', '')) ?? 0;
    if (name.isEmpty || target == null || target <= 0) {
      showError(context, 'Give the goal a name and an amount.');
      return;
    }
    final g = widget.goal;
    await ref
        .read(ledgerProvider.notifier)
        .saveGoal(
          g == null
              ? Goal(id: newId(), name: name, target: target, saved: saved, deadline: _by, createdAt: DateTime.now())
              : g.copyWith(name: name, target: target, saved: saved, deadline: _by, clearDeadline: _by == null),
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.goal == null ? 'New savings goal' : 'Edit goal',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              autofocus: widget.goal == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'What for?', hintText: 'Laptop, Goa trip, emergency fund'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _target,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Goal', prefixText: '₹ '),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _saved,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Saved already', prefixText: '₹ '),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), alignment: Alignment.centerLeft),
              icon: const Icon(Icons.event_outlined),
              label: Text(_by == null ? 'By when? (optional)' : 'By ${DateFormat('d MMM yyyy').format(_by!)}'),
              onPressed: () async {
                final now = DateTime.now();
                final d = await showDatePicker(
                  context: context,
                  initialDate: _by ?? DateTime(now.year, now.month + 6, now.day),
                  firstDate: now,
                  lastDate: DateTime(now.year + 15),
                );
                if (d != null) setState(() => _by = d);
              },
            ),
            if (_by != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: () => setState(() => _by = null), child: const Text('No deadline')),
              ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _save, child: Text(widget.goal == null ? 'Add goal' : 'Save')),
          ],
        ),
      ),
    );
  }
}

/// Home: goals at a glance, or a nudge to add one.
class GoalsHomeSection extends StatelessWidget {
  final Ledger ledger;
  const GoalsHomeSection({super.key, required this.ledger});

  @override
  Widget build(BuildContext context) {
    final goals = ledger.goals.where((g) => !g.reached).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Savings goals',
          trailing: TextButton(
            onPressed: () => context.push('/goals'),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            child: Text(ledger.goals.isEmpty ? 'Add one' : 'See all'),
          ),
        ),
        if (goals.isEmpty)
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
              leading: CircleAvatar(
                backgroundColor: Theme.of(context).colorScheme.tertiaryContainer,
                child: Icon(Icons.savings_rounded, color: Theme.of(context).colorScheme.onTertiaryContainer),
              ),
              title: Text(
                ledger.goals.isEmpty ? 'Saving for something?' : 'Every goal reached!',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                ledger.goals.isEmpty
                    ? 'Set a goal and see what to put aside each month.'
                    : 'Add a new one when you\'re ready.',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => ledger.goals.isEmpty ? editGoal(context) : context.push('/goals'),
            ),
          )
        else
          for (final g in goals.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GoalCard(goal: g, color: _goalColor(ledger.goals.indexOf(g)), compact: true),
            ),
      ],
    );
  }
}
