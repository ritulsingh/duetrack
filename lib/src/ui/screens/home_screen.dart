import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../theme.dart';
import '../../sheets/google_auth.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final profile = ref.watch(googleAuthProvider).profile;
    final first = profile?.name?.split(' ').first;
    final h = DateTime.now().hour;
    final greet = h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
    return Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: c.surface)),
        const AuroraGlow(),
        Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            toolbarHeight: 76,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat('EEEE, d MMMM').format(DateTime.now()),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: c.onSurfaceVariant),
                ),
                Text(first == null ? greet : '$greet, $first'),
              ],
            ),
            actions: [
              if (profile?.photoUrl != null)
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: GestureDetector(
                    onTap: () => context.go('/settings'),
                    child: CircleAvatar(radius: 20, backgroundImage: NetworkImage(profile!.photoUrl!)),
                  ),
                ),
            ],
          ),
          floatingActionButtonLocation: const AboveBarFab(),
          floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        tooltip: 'Add an expense to your sheet',
        onPressed: () => context.push('/quick-add'),
        icon: const Icon(Icons.add),
        label: const Text('Expense'),
      ),
          body: LedgerView(
            builder: (context, ledger) {
              final now = DateTime.now();
              final today = DateTime(now.year, now.month, now.day);
              final open = ledger.openDues;
              final overdue = open.where((d) => ledger.statusOf(d) == DueStatus.overdue).toList();
              final upcoming = open.where((d) => !d.dueDate.isBefore(today)).toList();
              final weekEnd = today.add(const Duration(days: 7));
              final monthEnd = DateTime(now.year, now.month + 1, 1).add(const Duration(days: 30));
              final thisWeek = upcoming.where((d) => d.dueDate.isBefore(weekEnd)).toList();
              final later = upcoming.where((d) => !d.dueDate.isBefore(weekEnd) && d.dueDate.isBefore(monthEnd)).take(10).toList();
              final next = overdue.isNotEmpty ? overdue.first : upcoming.firstOrNull;
              final soon = [...thisWeek, ...later].where((d) => d != next).take(10).toList();

              if (ledger.accounts.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _MonthCard(ledger: ledger),
                    const SizedBox(height: 24),
                    const EmptyState(
                      icon: Icons.account_balance_outlined,
                      title: 'Nothing tracked yet',
                      message: 'Add a loan from the Loans tab, or import your loans from a sheet in Settings.',
                    ),
                  ],
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 170),
                children: [
                  FadeSlideIn(child: _MonthCard(ledger: ledger)),
                  if (next != null) ...[
                    const SectionHeader('Next payment'),
                    FadeSlideIn(
                      index: 1,
                      child: _NextCard(ledger: ledger, due: next),
                    ),
                  ],
                  if (overdue.length > (next == overdue.firstOrNull ? 1 : 0)) ...[
                    SectionHeader('Overdue', trailing: _count(context, overdue.length, c.error)),
                    for (final (i, d) in overdue.where((d) => d != next).indexed)
                      DueTile(ledger: ledger, due: d, showPay: true, index: i + 2),
                  ],
                  if (soon.isNotEmpty) ...[
                    SectionHeader(
                      'Coming up',
                      trailing: TextButton(onPressed: () => context.go('/calendar'), child: const Text('Calendar')),
                    ),
                    UpcomingStrip(ledger: ledger, dues: soon),
                  ],
                  const SectionHeader('EMIs over the next year'),
                  FadeSlideIn(
                    index: 3,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: MonthlyOutgoChart(ledger: ledger),
                      ),
                    ),
                  ),
                  if (next == null)
                    const EmptyState(icon: Icons.celebration_outlined, title: 'All paid up', message: 'Nothing due right now.'),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _count(BuildContext context, int n, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
    decoration: BoxDecoration(color: color.withValues(alpha: .15), borderRadius: BorderRadius.circular(99)),
    child: Text(
      '$n',
      style: TextStyle(color: color, fontWeight: FontWeight.w700),
    ),
  );
}

/// This month at a glance: what's left, how much is done, and totals.
class _MonthCard extends StatelessWidget {
  final Ledger ledger;
  const _MonthCard({required this.ledger});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final end = DateTime(now.year, now.month + 1, 1);
    final start = DateTime(now.year, now.month, 1);
    final monthDues = ledger.dues.where((d) => !d.dueDate.isBefore(start) && d.dueDate.isBefore(end)).toList();
    final monthTotal = monthDues.fold(0.0, (s, d) => s + d.amount);
    final monthPaid = monthDues.fold(0.0, (s, d) => s + (d.amount - ledger.remainingFor(d)));
    final left = ledger.leftThisMonth(); // includes anything overdue
    final progress = monthTotal == 0 ? 0.0 : (monthPaid / monthTotal).clamp(0.0, 1.0);
    const fg = Colors.white;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(colors: [brand, brandViolet], begin: Alignment.topLeft, end: Alignment.bottomRight),
        boxShadow: [BoxShadow(color: brand.withValues(alpha: .35), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Left to pay in ${DateFormat('MMMM').format(now)}', style: TextStyle(color: fg.withValues(alpha: .8))),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: CountUp(
                        value: left.roundToDouble(),
                        format: (v) => money(v.roundToDouble()),
                        style: const TextStyle(color: fg, fontSize: 36, fontWeight: FontWeight.w800, letterSpacing: -1),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ProgressRing(
                value: progress,
                size: 80,
                stroke: 9,
                color: Colors.white,
                track: fg.withValues(alpha: .22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${(progress * 100).round()}%',
                      style: const TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 18),
                    ),
                    Text('paid', style: TextStyle(color: fg.withValues(alpha: .75), fontSize: 10)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            monthTotal == 0
                ? 'Nothing due this month'
                : '${money(monthPaid.roundToDouble())} of ${money(monthTotal.roundToDouble())} paid this month',
            style: TextStyle(color: fg.withValues(alpha: .8), fontSize: 13),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Stat(
                label: 'All loans left',
                value: money(ledger.totalOutstanding.roundToDouble()),
                hint: 'incl. future interest',
              ),
              _Stat(
                label: 'Set aside',
                value: money(ledger.reserve),
                onTap: () => context.go('/settings'),
                hint: ledger.reserve == 0
                    ? 'Tap to add'
                    : (ledger.reserve >= left
                          ? 'Covers this month'
                          : 'Short by ${money((left - ledger.reserve).roundToDouble())}'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final String? hint;
  final VoidCallback? onTap;
  const _Stat({required this.label, required this.value, this.hint, this.onTap});

  @override
  Widget build(BuildContext context) {
    const fg = Colors.white;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: fg.withValues(alpha: .75), fontSize: 12)),
            Text(
              value,
              style: const TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 17, fontFeatures: tabular),
            ),
            if (hint != null) Text(hint!, style: TextStyle(color: fg.withValues(alpha: .65), fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

/// The very next payment, big, with a one-tap way to mark it paid.
class _NextCard extends ConsumerWidget {
  final Ledger ledger;
  final Due due;
  const _NextCard({required this.ledger, required this.due});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final account = ledger.account(due.accountId);
    final status = ledger.statusOf(due);
    final late = status == DueStatus.overdue;
    final whenColor = late
        ? c.error
        : (status == DueStatus.dueToday || status == DueStatus.dueSoon ? statusStyle(status, c).color : c.onSurfaceVariant);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/due/${due.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  LenderAvatar(account?.name ?? '?', size: 48),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(account?.name ?? 'Payment', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                        Text(
                          '${due.title} · ${shortDate(due.dueDate)}',
                          style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(money(ledger.remainingFor(due)), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
                      Text(
                        dueWhen(due.dueDate),
                        style: TextStyle(color: whenColor, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                onPressed: () => quickPay(context, ref, ledger, due),
                icon: const Icon(Icons.check),
                label: const Text('Mark as paid'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
