import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models.dart';
import '../../diary/diary.dart';
import '../../notifications/reminder_prefs.dart';
import '../../sheets/budget.dart';
import '../../sheets/spend_log.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Expenses from the spending sheet, or null when no sheet is connected (or
/// it hasn't loaded yet).
final spendEntriesProvider = Provider<List<SpendEntry>?>((ref) {
  final log = ref.watch(spendLogProvider).value;
  return log == null ? null : spendEntries(log.table);
});

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

String dayLabel(DateTime d, {DateTime? now}) {
  final today = _day(now ?? DateTime.now());
  final diff = today.difference(_day(d)).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return DateFormat(d.year == today.year ? 'EEEE, d MMM' : 'EEE, d MMM yyyy').format(d);
}

// ---------------------------------------------------------------- Briefing card

/// The top of Home: what today holds, plus the way into your days and the
/// assistant.
class BriefingCard extends ConsumerWidget {
  final Ledger ledger;
  const BriefingCard({super.key, required this.ledger});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final prefs = ref.watch(reminderPrefsProvider).value ?? const ReminderPrefs();
    final lines = morningBriefing(
      ledger,
      ref.watch(spendEntriesProvider),
      now: now,
      restDay: prefs.restDay,
      budget: ref.watch(budgetProvider),
    );
    IconData icon(BriefKind k) => switch (k) {
      BriefKind.due => Icons.event_rounded,
      BriefKind.gym => Icons.fitness_center_rounded,
      BriefKind.money => Icons.receipt_long_rounded,
      BriefKind.body => Icons.monitor_weight_outlined,
    };
    final green = const Color(0xFF22A06B);
    Color tone(BriefLine l) => l.urgent
        ? c.error
        : switch (l.kind) {
            BriefKind.due => c.primary,
            BriefKind.gym => const Color(0xFF7C4DFF),
            BriefKind.money => const Color(0xFFE8890C),
            BriefKind.body => green,
          };
    final h = now.hour;
    final (greetIcon, greetColor, part) = h < 12
        ? (Icons.wb_sunny_rounded, Colors.amber.shade600, 'morning')
        : h < 17
        ? (Icons.wb_twilight_rounded, Colors.orange.shade600, 'afternoon')
        : (Icons.nights_stay_rounded, Colors.indigo.shade300, 'evening');
    final urgent = lines.where((l) => l.urgent).length;

    Widget tile(BriefLine l) {
      final t = tone(l);
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: t.withValues(alpha: l.urgent ? .10 : .06),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: l.route == null ? null : () => _open(context, l.route!),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: t.withValues(alpha: .16), shape: BoxShape.circle),
                    child: Icon(icon(l.kind), size: 17, color: t),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l.text,
                      style: TextStyle(
                        height: 1.3,
                        color: l.urgent ? c.error : null,
                        fontWeight: l.urgent ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (l.route != null) Icon(Icons.chevron_right_rounded, color: t.withValues(alpha: .8)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(greetIcon, color: greetColor, size: 22),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Your day', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: (urgent > 0 ? c.error : green).withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    urgent > 0
                        ? '$urgent needs you'
                        : lines.isEmpty
                        ? 'All clear'
                        : 'All good this $part',
                    style: TextStyle(color: urgent > 0 ? c.error : green, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final l in lines) tile(l),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    onPressed: () => context.push('/days'),
                    icon: const Icon(Icons.auto_stories_outlined, size: 18),
                    label: const Text('Your days'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => context.push('/ask'),
                    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: const Text('Ask'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Tabs are switched to; other pages open on top.
void _open(BuildContext context, String route) {
  const tabs = {'/', '/accounts', '/gym', '/sheets'};
  tabs.contains(route) ? context.go(route) : context.push(route);
}

// ---------------------------------------------------------------- Timeline

/// Your days, newest first: what you spent and paid, your workouts and
/// check-ins, together.
class TimelineScreen extends ConsumerStatefulWidget {
  const TimelineScreen({super.key});

  @override
  ConsumerState<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends ConsumerState<TimelineScreen> {
  var _days = 30;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final spends = ref.watch(spendEntriesProvider);
    final loadingSheet = ref.watch(spendLogProvider).isLoading;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your days'),
        actions: [
          IconButton(
            tooltip: 'Your week',
            icon: const Icon(Icons.insights_rounded),
            onPressed: () => context.push('/week'),
          ),
          IconButton(
            tooltip: 'Year wrapped',
            icon: const Icon(Icons.card_giftcard_rounded),
            onPressed: () => context.push('/wrapped?year=${DateTime.now().year}'),
          ),
          IconButton(
            tooltip: 'Ask DueTrack',
            icon: const Icon(Icons.auto_awesome_rounded),
            onPressed: () => context.push('/ask'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: LedgerView(
        builder: (context, ledger) {
          final now = DateTime.now();
          final from = _day(now).subtract(Duration(days: _days - 1));
          final days = timeline(ledger, spends ?? const [], from: from, to: now);
          final older = [
            ...ledger.payments.map((p) => p.paidOn),
            ...ledger.workouts.map((w) => w.date),
            ...?spends?.map((s) => s.date),
          ].any((d) => _day(d).isBefore(from));
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
            children: [
              if (loadingSheet)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 10),
                      Text('Loading your spending sheet…', style: TextStyle(color: c.onSurfaceVariant)),
                    ],
                  ),
                ),
              if (days.isEmpty)
                const EmptyState(
                  icon: Icons.auto_stories_outlined,
                  title: 'Nothing here yet',
                  message: 'Expenses, payments, workouts and check-ins will show up here, day by day.',
                ),
              for (final d in days) _DayBlock(day: d),
              if (older)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() => _days += 30),
                    icon: const Icon(Icons.history_rounded),
                    label: const Text('Show 30 more days'),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _DayBlock extends StatelessWidget {
  final DiaryDay day;
  const _DayBlock({required this.day});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final spent = day.spent;
    (IconData, Color) look(DayEventKind k) => switch (k) {
      DayEventKind.spend => (Icons.receipt_long_rounded, Colors.orange.shade700),
      DayEventKind.payment => (Icons.account_balance_rounded, c.primary),
      DayEventKind.workout => (Icons.fitness_center_rounded, Colors.deepPurple.shade400),
      DayEventKind.body => (Icons.monitor_weight_outlined, Colors.blue.shade600),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(dayLabel(day.date), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              if (spent > 0)
                Text(
                  money(spent),
                  style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.w600, fontFeatures: tabular),
                ),
            ],
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final e in day.events)
                ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    radius: 17,
                    backgroundColor: look(e.kind).$2.withValues(alpha: .12),
                    child: Icon(look(e.kind).$1, size: 18, color: look(e.kind).$2),
                  ),
                  title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: e.detail.isEmpty ? null : Text(e.detail),
                  trailing: e.amount == null
                      ? (e.route == null ? null : const Icon(Icons.chevron_right_rounded))
                      : Text(
                          money(e.amount!),
                          style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabular),
                        ),
                  onTap: e.route == null ? null : () => context.push(e.route!),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Wrapped popup

/// In December, once a day when Home opens: your year wrapped is ready.
/// Shows nothing itself.
class WrappedPopup extends StatefulWidget {
  const WrappedPopup({super.key});

  @override
  State<WrappedPopup> createState() => _WrappedPopupState();
}

class _WrappedPopupState extends State<WrappedPopup> {
  static const _key = 'duetrack.wrappedPopupDay';

  @override
  void initState() {
    super.initState();
    _maybeShow();
  }

  Future<void> _maybeShow() async {
    final now = DateTime.now();
    if (now.month != 12) return;
    final today = DateFormat('yyyy-MM-dd').format(now);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_key) == today) return;
    await prefs.setString(_key, today);
    // Let Home settle first.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    final open = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Center(child: Text('🎁', style: TextStyle(fontSize: 44))),
        title: Text('Your ${now.year} wrapped is ready', textAlign: TextAlign.center),
        content: const Text('Your year in loans paid, money spent and workouts done.', textAlign: TextAlign.center),
        actions: [
          Row(
            children: [
              Expanded(
                child: TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Later')),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Open it')),
              ),
            ],
          ),
        ],
      ),
    );
    if (open == true && mounted) context.push('/wrapped?year=${now.year}');
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
