import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(DateFormat('EEEE, d MMMM').format(DateTime.now()),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: c.onSurfaceVariant)),
          const Text('Your payments'),
        ]),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        tooltip: 'Add loan or card',
        onPressed: () => context.push('/entry'),
        child: const Icon(Icons.add),
      ),
      body: LedgerView(builder: (context, ledger) {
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

        if (ledger.accounts.isEmpty) {
          return ListView(padding: const EdgeInsets.all(16), children: [
            _MonthCard(ledger: ledger),
            const SizedBox(height: 24),
            const EmptyState(
              icon: Icons.account_balance_outlined,
              title: 'Nothing tracked yet',
              message: 'Tap + to add a loan or card, or import your loans from a sheet in Settings.',
            ),
          ]);
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
          children: [
            _MonthCard(ledger: ledger),
            if (next != null) ...[
              const SectionHeader('Next payment'),
              _NextCard(ledger: ledger, due: next),
            ],
            if (overdue.length > (next == overdue.firstOrNull ? 1 : 0)) ...[
              SectionHeader('Overdue', trailing: _count(context, overdue.length, c.error)),
              for (final d in overdue.where((d) => d != next)) DueTile(ledger: ledger, due: d, showPay: true),
            ],
            if (thisWeek.where((d) => d != next).isNotEmpty) ...[
              const SectionHeader('This week'),
              for (final d in thisWeek.where((d) => d != next)) DueTile(ledger: ledger, due: d, showPay: true),
            ],
            if (later.isNotEmpty) ...[
              const SectionHeader('Coming up'),
              for (final d in later) DueTile(ledger: ledger, due: d),
            ],
            if (next == null)
              const EmptyState(icon: Icons.celebration_outlined, title: 'All paid up', message: 'Nothing due right now.'),
          ],
        );
      }),
    );
  }

  Widget _count(BuildContext context, int n, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: .15), borderRadius: BorderRadius.circular(99)),
        child: Text('$n', style: TextStyle(color: color, fontWeight: FontWeight.w700)),
      );
}

/// This month at a glance: what's left, how much is done, and totals.
class _MonthCard extends StatelessWidget {
  final Ledger ledger;
  const _MonthCard({required this.ledger});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final end = DateTime(now.year, now.month + 1, 1);
    final start = DateTime(now.year, now.month, 1);
    final monthDues = ledger.dues.where((d) => !d.dueDate.isBefore(start) && d.dueDate.isBefore(end)).toList();
    final monthTotal = monthDues.fold(0.0, (s, d) => s + d.amount);
    final monthPaid = monthDues.fold(0.0, (s, d) => s + (d.amount - ledger.remainingFor(d)));
    final left = ledger.leftThisMonth(); // includes anything overdue
    final progress = monthTotal == 0 ? 0.0 : (monthPaid / monthTotal).clamp(0.0, 1.0);
    final fg = c.onPrimaryContainer;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Left to pay in ${DateFormat('MMMM').format(now)}', style: TextStyle(color: fg.withValues(alpha: .8))),
        const SizedBox(height: 2),
        Text(money(left.roundToDouble()),
            style: TextStyle(color: fg, fontSize: 36, fontWeight: FontWeight.w800, letterSpacing: -1)),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            color: fg,
            backgroundColor: fg.withValues(alpha: .15),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          monthTotal == 0 ? 'Nothing due this month' : '${money(monthPaid.roundToDouble())} of ${money(monthTotal.roundToDouble())} paid this month',
          style: TextStyle(color: fg.withValues(alpha: .8), fontSize: 13),
        ),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Stat(label: 'All loans left', value: money(ledger.totalOutstanding.roundToDouble()), hint: 'All EMIs, incl. interest'),
          _Stat(
            label: 'Set aside',
            value: money(ledger.reserve),
            onTap: () => context.go('/settings'),
            hint: ledger.reserve == 0 ? 'Tap to add' : (ledger.reserve >= left ? 'Covers this month' : 'Short by ${money((left - ledger.reserve).roundToDouble())}'),
          ),
        ]),
      ]),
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
    final fg = Theme.of(context).colorScheme.onPrimaryContainer;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: fg.withValues(alpha: .75), fontSize: 12)),
          Text(value, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 17)),
          if (hint != null) Text(hint!, style: TextStyle(color: fg.withValues(alpha: .65), fontSize: 11)),
        ]),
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
    final whenColor = late ? c.error : (status == DueStatus.dueToday || status == DueStatus.dueSoon ? statusStyle(status, c).color : c.onSurfaceVariant);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/due/${due.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              LenderAvatar(account?.name ?? '?', size: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(account?.name ?? 'Payment', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                  Text('${due.title} · ${shortDate(due.dueDate)}', style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(money(ledger.remainingFor(due)), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
                Text(dueWhen(due.dueDate), style: TextStyle(color: whenColor, fontWeight: FontWeight.w700, fontSize: 13)),
              ]),
            ]),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
              onPressed: () => quickPay(context, ref, ledger, due),
              icon: const Icon(Icons.check),
              label: const Text('Mark as paid'),
            ),
          ]),
        ),
      ),
    );
  }
}
