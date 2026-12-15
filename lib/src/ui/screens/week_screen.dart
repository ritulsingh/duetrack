import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../daily/daily.dart';
import '../../daily/week_review.dart';
import '../../sheets/cashflow.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import 'diary_screen.dart';

/// Sunday's look back: spending against last week, the gym, what's next.
class WeekReviewScreen extends ConsumerWidget {
  const WeekReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final entries = ref.watch(spendEntriesProvider);
    final flow = ref.watch(cashFlowProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Your week')),
      body: LedgerView(
        builder: (context, ledger) {
          final w = weekReview(ledger, entries ?? const [], DateTime.now());
          final change = w.change;
          final fmt = DateFormat('d MMM');
          final maxDay = w.byDay.fold(0.0, (m, v) => v > m ? v : m);
          const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
          final today = DateTime.now().weekday - 1;
          final muted = TextStyle(color: c.onSurfaceVariant, fontSize: 13);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
            children: [
              Text('${fmt.format(w.start)} – ${fmt.format(w.end)}', style: muted),
              const SizedBox(height: 10),
              FadeSlideIn(
                index: 0,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Spent this week', style: muted),
                        Text(
                          entries == null ? '…' : money(w.spent),
                          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, fontFeatures: tabular),
                        ),
                        if (change != null)
                          Text(
                            change.abs() < .02
                                ? 'About the same as last week (${money(w.lastWeek)})'
                                : '${(change.abs() * 100).round()}% ${change < 0 ? 'less' : 'more'} than last week (${money(w.lastWeek)})',
                            style: TextStyle(
                              color: change <= 0 ? const Color(0xFF22A06B) : c.error,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        Text('Everyday spending; EMIs are under Loans.', style: muted.copyWith(fontSize: 11)),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 90,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (var i = 0; i < 7; i++)
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Container(
                                        margin: const EdgeInsets.symmetric(horizontal: 5),
                                        height: maxDay <= 0 ? 3 : 3 + 62 * (w.byDay[i] / maxDay),
                                        decoration: BoxDecoration(
                                          color: i == today ? c.primary : c.primary.withValues(alpha: .35),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        letters[i],
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: c.onSurfaceVariant,
                                          fontWeight: i == today ? FontWeight.w800 : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (w.top.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final t in w.top.take(3))
                                Chip(visualDensity: VisualDensity.compact, label: Text('${t.key} ${money(t.value)}')),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (flow != null) ...[
                const SectionHeader('Till payday'),
                FadeSlideIn(
                  index: 1,
                  child: Card(
                    child: ListTile(
                      leading: const Icon(Icons.account_balance_wallet_rounded),
                      title: Text(
                        flow.free < 0 ? 'Short by ${money(-flow.free)}' : '${money(flow.free)} left to spend',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        flow.free <= 0
                            ? 'Payday ${fmt.format(flow.end)}'
                            : 'About ${money(safeOn(flow, DateTime.now().add(const Duration(days: 1)), DateTime.now()).floorToDouble())} a day · payday ${fmt.format(flow.end)}',
                      ),
                    ),
                  ),
                ),
              ],
              const SectionHeader('Gym'),
              FadeSlideIn(
                index: 2,
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.fitness_center_rounded),
                    title: Text(
                      w.gymDays == 0 ? 'No workouts this week' : '${w.gymDays} gym day${w.gymDays == 1 ? '' : 's'}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text('Sets, kg moved and new bests'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/gym/week'),
                  ),
                ),
              ),
              SectionHeader(
                'Due next week',
                trailing: w.nextDues.isEmpty
                    ? null
                    : Text(money(w.nextDueTotal), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              FadeSlideIn(
                index: 3,
                child: Card(
                  child: w.nextDues.isEmpty
                      ? const ListTile(
                          leading: Icon(Icons.event_available_rounded),
                          title: Text('Nothing due next week'),
                        )
                      : Column(
                          children: [
                            for (final d in w.nextDues)
                              ListTile(
                                dense: true,
                                leading: const Icon(Icons.event_rounded),
                                title: Text(d.name),
                                subtitle: Text(DateFormat('EEE, d MMM').format(d.date)),
                                trailing: Text(
                                  money(d.amount),
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabular),
                                ),
                              ),
                          ],
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
