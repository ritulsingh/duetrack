import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../notifications/reminder_prefs.dart';
import '../../sheets/daily_log.dart';
import '../../sheets/spend_log.dart';
import '../../sms/bank_sms.dart';
import '../../sms/sms_store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/spend_setup.dart';
import 'sms_screen.dart';

/// Catch up on today in a few taps: your streak, what's logged so far,
/// payments from bank SMS, and the things you buy most as one-tap chips.
/// The evening reminder opens this.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  /// Chips being saved right now, so a double tap doesn't add twice.
  final _saving = <String>{};

  @override
  void initState() {
    super.initState();
    // "Spent nothing" may have been tapped on a notification meanwhile.
    ref.read(noSpendDaysProvider.notifier).reload();
  }

  Future<void> _addUsual(LogTarget log, UsualItem u) async {
    if (!_saving.add(u.desc)) return;
    setState(() {});
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      final w = await addExpense(ref, log, amount: u.amount, description: u.desc, category: u.category);
      await ref.read(lastLoggedProvider.notifier).markToday();
      HapticFeedback.mediumImpact();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Added ${u.desc} · ${money(u.amount)}'),
            persist: false,
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                try {
                  await clearCells(container, log, w.row, w.columns);
                } catch (e) {
                  messenger.showSnackBar(SnackBar(content: Text('Could not undo. ${friendlyError(e)}')));
                }
              },
            ),
          ),
        );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      _saving.remove(u.desc);
      if (mounted) setState(() {});
    }
  }

  Future<void> _nothing() async {
    await ref.read(noSpendDaysProvider.notifier).markToday();
    HapticFeedback.lightImpact();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Marked today as no spend. Your streak is safe.")),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final logAsync = ref.watch(spendLogProvider);
    final log = logAsync.value;
    final noSpend = ref.watch(noSpendDaysProvider);
    final now = DateTime.now();

    if (log == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Today')),
        body: logAsync.isLoading
            ? const SkeletonList(rows: 4, header: false)
            : ListView(padding: const EdgeInsets.all(16), children: const [SpendSetupCard()]),
      );
    }

    final entries = todaysEntries(log.table, now);
    final total = entries.fold(0.0, (a, e) => a + e.amount);
    final days = loggedDays(log.table);
    final lastLogged = ref.watch(lastLoggedProvider);
    if (lastLogged != null) days.add(dayKey(lastLogged));
    final streak = logStreak(days, noSpend, now);
    final markedNothing = noSpend.contains(dayKey(now));
    final doneToday = entries.isNotEmpty || markedNothing;
    final usual = usualItems(log.table, now);
    final sms = smsSupported ? (ref.watch(smsTxnsProvider).value ?? const <BankTxn>[]) : const <BankTxn>[];

    return Scaffold(
      appBar: AppBar(title: Text('Today · ${DateFormat('d MMM').format(now)}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          FadeSlideIn(
            child: Card(
              color: doneToday ? c.primaryContainer : c.tertiaryContainer,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Row(
                  children: [
                    Text(streak > 0 ? '🔥' : '✍️', style: const TextStyle(fontSize: 34)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            streak == 0
                                ? 'Start a streak today'
                                : '$streak-day streak',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            entries.isNotEmpty
                                ? '${money(total)} logged today in ${entries.length} '
                                      '${entries.length == 1 ? 'entry' : 'entries'}'
                                : markedNothing
                                ? 'No spending today. All done.'
                                : 'Nothing logged yet today. Add it below.',
                            style: TextStyle(color: c.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (sms.isNotEmpty) ...[
            const SectionHeader('From your bank SMS'),
            for (final t in sms.take(5))
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(Icons.sms_outlined, color: c.primary),
                  title: Text(t.merchant.isEmpty ? 'Payment' : t.merchant),
                  subtitle: Text('${DateFormat('d MMM, h:mm a').format(t.date)} · ${t.sender}'),
                  trailing: FilledButton.tonal(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                    onPressed: () => addFromSms(context, ref, t),
                    child: Text('Add ${money(t.amount)}'),
                  ),
                ),
              ),
            if (sms.length > 5)
              TextButton(onPressed: () => context.push('/sms'), child: Text('See all ${sms.length}')),
          ],
          if (usual.isNotEmpty) ...[
            const SectionHeader('Your usual · one tap adds it'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final u in usual)
                  ActionChip(
                    avatar: _saving.contains(u.desc)
                        ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.add_rounded, size: 18),
                    label: Text('${u.desc} · ${money(u.amount)}'),
                    onPressed: () => _addUsual(log, u),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => context.push('/quick-add'),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Something else'),
          ),
          if (!doneToday) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _nothing,
              icon: const Icon(Icons.do_not_disturb_on_outlined),
              label: const Text('I spent nothing today'),
            ),
          ],
          if (entries.isNotEmpty) ...[
            const SectionHeader('Logged today'),
            Card(
              child: Column(
                children: [
                  for (final e in entries)
                    ListTile(
                      dense: true,
                      title: Text(e.desc.isEmpty ? 'Expense' : e.desc),
                      trailing: Text(
                        money(e.amount),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabular),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Home: a nudge to catch up while nothing is logged today.
class TodayHomeCard extends ConsumerWidget {
  const TodayHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final log = ref.watch(spendLogProvider).value;
    if (log == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final noSpend = ref.watch(noSpendDaysProvider);
    final days = loggedDays(log.table);
    final last = ref.watch(lastLoggedProvider);
    if (last != null) days.add(dayKey(last));
    final streak = logStreak(days, noSpend, now);
    final c = Theme.of(context).colorScheme;
    if (days.contains(dayKey(now)) || noSpend.contains(dayKey(now))) {
      // Done for today: a slim line that keeps the streak in sight.
      final spent = todaysEntries(log.table, now).fold(0.0, (s, e) => s + e.amount);
      return Card(
        margin: const EdgeInsets.only(top: 12),
        child: InkWell(
          onTap: () => context.push('/today'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            child: Row(
              children: [
                const Text('🔥', style: TextStyle(fontSize: 20)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    [
                      '$streak-day streak',
                      spent > 0 ? '${money(spent)} today' : 'No spend today',
                    ].join(' · '),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(onPressed: () => context.push('/today'), child: const Text('Add more')),
              ],
            ),
          ),
        ),
      );
    }
    return Card(
      margin: const EdgeInsets.only(top: 12),
      color: c.tertiaryContainer,
      child: InkWell(
        onTap: () => context.push('/today'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Text(streak > 0 ? '🔥' : '✍️', style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nothing logged today',
                      style: TextStyle(fontWeight: FontWeight.w700, color: c.onTertiaryContainer),
                    ),
                    Text(
                      streak > 0
                          ? 'Keep your $streak-day streak · tap to catch up'
                          : 'Tap to add today in a few seconds',
                      style: TextStyle(color: c.onTertiaryContainer.withValues(alpha: .8), fontSize: 12),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.onTertiaryContainer),
            ],
          ),
        ),
      ),
    );
  }
}
