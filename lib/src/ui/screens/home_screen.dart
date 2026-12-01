import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../../sheets/google_auth.dart';
import '../../sheets/spend_log.dart';
import '../theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/sheet_style.dart';
import '../widgets/spend_setup.dart';

/// Home, in three calm blocks: this month, what's next, and every loan.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final profile = ref.watch(googleAuthProvider).profile;
    final first = profile?.name?.split(' ').first;
    final h = DateTime.now().hour;
    final greet = h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(DateFormat('EEEE, d MMMM').format(DateTime.now()),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: c.onSurfaceVariant)),
          Text(first == null ? greet : '$greet, $first'),
        ]),
        actions: [
          if (profile?.photoUrl != null)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: GestureDetector(
                onTap: () => context.go('/settings'),
                child: CircleAvatar(radius: 18, backgroundImage: NetworkImage(profile!.photoUrl!)),
              ),
            ),
        ],
      ),
      body: LedgerView(builder: (context, ledger) {
        final next = ledger.openDues.take(3).toList();
        return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 120), children: [
          FadeSlideIn(child: _Hero(ledger: ledger)),
          if (ledger.accounts.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: EmptyState(
                icon: Icons.account_balance_outlined,
                title: 'Nothing tracked yet',
                message: 'Tap + below to add a loan, or import your loans from a sheet in Profile.',
              ),
            )
          else ...[
            const _Spending(),
            SectionHeader('Next up', trailing: _link('Calendar', () => context.push('/calendar'))),
            if (next.isEmpty)
              const EmptyState(icon: Icons.celebration_outlined, title: 'All paid up', message: 'Nothing left to pay.')
            else
              FadeSlideIn(
                index: 1,
                child: GroupCard(children: [
                  for (final (i, d) in next.indexed) DueTile(ledger: ledger, due: d, showPay: true, flat: true, index: i),
                ]),
              ),
            SectionHeader('Your loans', trailing: _link('See all', () => context.go('/accounts'))),
            FadeSlideIn(index: 2, child: _Loans(ledger: ledger)),
          ],
        ]);
      }),
    );
  }

  Widget _link(String text, VoidCallback onTap) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
        child: Text(text),
      );
}

/// This month's number, and underneath the bigger picture: everything left
/// and when it all ends.
class _Hero extends StatelessWidget {
  final Ledger ledger;
  const _Hero({required this.ledger});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);
    final start = DateTime(now.year, now.month);
    final end = DateTime(now.year, now.month + 1);
    final monthDues = ledger.dues.where((d) => !d.dueDate.isBefore(start) && d.dueDate.isBefore(end)).toList();
    final total = monthDues.fold(0.0, (s, d) => s + d.amount);
    final paid = monthDues.fold(0.0, (s, d) => s + (d.amount - ledger.remainingFor(d)));
    final left = ledger.leftThisMonth();
    final progress = total == 0 ? 0.0 : (paid / total).clamp(0.0, 1.0);
    final open = ledger.openDues;
    final allLeft = ledger.totalOutstanding;
    final freeBy = open.isEmpty ? null : open.last.dueDate;
    final months = freeBy == null ? 0 : (freeBy.difference(today).inDays / 30.4).round();

    const fg = Colors.white;
    final soft = fg.withValues(alpha: .75);
    Widget fact(String label, String value) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: soft, fontSize: 12)),
            const SizedBox(height: 2),
            Text(value, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 15, fontFeatures: tabular)),
          ]),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 22, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(colors: [brand, brandAccent], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Left to pay in ${DateFormat('MMMM').format(now)}', style: TextStyle(color: soft)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: CountUp(
                  value: left.roundToDouble(),
                  format: (v) => money(v.roundToDouble()),
                  style: const TextStyle(color: fg, fontSize: 38, fontWeight: FontWeight.w700, letterSpacing: -1),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                total == 0 ? 'Nothing due this month' : '${money(paid.roundToDouble())} of ${money(total.roundToDouble())} paid',
                style: TextStyle(color: soft, fontSize: 13),
              ),
            ]),
          ),
          ProgressRing(
            value: progress,
            size: 72,
            stroke: 7,
            color: fg,
            track: fg.withValues(alpha: .22),
            child: Text('${(progress * 100).round()}%', style: const TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 16)),
          ),
        ]),
        if (freeBy != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Divider(height: 1, color: fg.withValues(alpha: .2)),
          ),
          Row(children: [
            fact('Left on all loans', money(allLeft.roundToDouble())),
            fact('Debt-free', '${DateFormat('MMM yyyy').format(freeBy)} · ${months}m'),
          ]),
        ],
      ]),
    );
  }
}

/// One quiet line per loan: name, what's left, and a bar for how far along.
class _Loans extends StatelessWidget {
  final Ledger ledger;
  const _Loans({required this.ledger});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final colors = lenderColors(ledger);
    final rows = [
      for (final a in ledger.accounts)
        if (ledger.outstandingFor(a.id) > 0.5) a,
    ]..sort((a, b) => ledger.outstandingFor(b.id).compareTo(ledger.outstandingFor(a.id)));
    if (rows.isEmpty) {
      return const Card(child: Padding(padding: EdgeInsets.all(20), child: Center(child: Text('Every loan is paid off'))));
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          for (final a in rows)
            InkWell(
              onTap: () => context.push('/account/${a.id}'),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                child: Builder(builder: (context) {
                  final dues = ledger.duesFor(a.id).where((d) => d.title != 'Paid before DueTrack').toList();
                  final done = dues.isEmpty ? 0.0 : dues.where(ledger.isPaid).length / dues.length;
                  return Column(children: [
                    Row(children: [
                      Expanded(
                        child: Text(a.name,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      ),
                      Text(money(ledger.outstandingFor(a.id).roundToDouble()),
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, fontFeatures: tabular)),
                    ]),
                    const SizedBox(height: 8),
                    AnimatedBar(value: done, height: 4, color: colors[a.id], background: c.onSurface.withValues(alpha: .08)),
                  ]);
                }),
              ),
            ),
        ]),
      ),
    );
  }
}

/// This month's spending from your sheet, with a quick way to add more.
/// Shows nothing until a spending log is connected.
class _Spending extends ConsumerWidget {
  const _Spending();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(spendLogProvider);
    final log = st.value;
    if (log == null) {
      // Loaded and nothing found: offer to set one up, unless put away.
      final none = st.hasValue && !st.isLoading;
      return none && !ref.watch(spendSetupHiddenProvider) ? const SpendSetupCard(dismissible: true) : const SizedBox.shrink();
    }
    final c = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final s = monthSpend(log.table, now);
    final total = s.top.fold(0.0, (a, e) => a + e.value);
    final top = s.top.take(3).toList();
    final hint = [
      if (s.today > 0) '${money(s.today.roundToDouble())} today',
      if (s.lastMonth > 0) '${money(s.lastMonth.roundToDouble())} last month',
    ].join(' · ');

    return FadeSlideIn(
      index: 1,
      child: Card(
        margin: const EdgeInsets.only(top: 12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/sheet/${log.sheetId}?tab=${log.tab.gid}'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Spent in ${DateFormat('MMMM').format(now)}', style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
                    const SizedBox(height: 2),
                    Text(money(s.month.roundToDouble()),
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 24, fontFeatures: tabular)),
                    if (hint.isNotEmpty) Text(hint, style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                  ]),
                ),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
                  onPressed: () => context.push('/quick-add'),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                ),
              ]),
              if (top.isNotEmpty && total > 0) ...[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: SizedBox(
                    height: 6,
                    child: Row(children: [
                      for (final (i, e) in top.indexed)
                        Expanded(flex: (e.value / total * 1000).round().clamp(1, 1000), child: Container(color: chartPalette[i])),
                      if (s.top.length > 3)
                        Expanded(
                          flex: ((total - top.fold(0.0, (a, e) => a + e.value)) / total * 1000).round().clamp(1, 1000),
                          child: Container(color: c.onSurface.withValues(alpha: .12)),
                        ),
                    ]),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 14, runSpacing: 6, children: [
                  for (final (i, e) in top.indexed)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: chartPalette[i], shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Text('${e.key} ${money(e.value.roundToDouble())}', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                    ]),
                ]),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
