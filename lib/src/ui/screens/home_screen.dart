import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../../sheets/budget.dart';
import '../../sheets/google_auth.dart';
import '../../sheets/spend_log.dart';
import '../theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/sheet_style.dart';
import '../widgets/spend_setup.dart';
import '../widgets/sync_banner.dart';
import '../widgets/loan_wallet.dart';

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
        return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 120), children: [
          const SyncBanner(),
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
            SectionHeader('Your loans', trailing: _link('Calendar', () => context.push('/calendar'))),
            FadeSlideIn(index: 2, child: LoanWallet(ledger: ledger)),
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

/// This month's spending from your sheet, against your limit if you set
/// one. Tap for the full breakdown.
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
    final budget = ref.watch(budgetProvider);
    if (budget != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => warnIfOverBudget(s.month, budget, now));
    }
    final top = s.top.take(3).toList();
    final hint = [
      if (s.today > 0) '${money(s.today)} today',
      if (s.lastMonth > 0) '${money(s.lastMonth)} last month',
    ].join(' · ');

    Widget budgetBar(double b) {
      final level = budgetLevel(s.month, b);
      final tone = switch (level) { 100 => c.error, 80 => const Color(0xFFE8890C), _ => c.primary };
      final left = b - s.month;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AnimatedBar(value: (s.month / b).clamp(0.0, 1.0), height: 8, color: tone, background: c.onSurface.withValues(alpha: .08)),
        const SizedBox(height: 6),
        Row(children: [
          Text(left >= 0 ? '${money(left)} left of ${money(b)}' : '${money(-left)} over your ${money(b)} limit',
              style: TextStyle(color: level == 0 ? c.onSurfaceVariant : tone, fontSize: 12, fontWeight: FontWeight.w600)),
          const Spacer(),
          GestureDetector(
            onTap: () => editBudget(context, ref),
            child: Text('Change', style: TextStyle(color: c.primary, fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        ]),
      ]);
    }

    return FadeSlideIn(
      index: 1,
      child: Card(
        margin: const EdgeInsets.only(top: 12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/spending'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Spent in ${DateFormat('MMMM').format(now)}', style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
                    const SizedBox(height: 2),
                    Text(money(s.month), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 24, fontFeatures: tabular)),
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
              const SizedBox(height: 14),
              if (budget != null)
                budgetBar(budget)
              else
                GestureDetector(
                  onTap: () => editBudget(context, ref),
                  child: Row(children: [
                    Icon(Icons.flag_outlined, size: 16, color: c.primary),
                    const SizedBox(width: 6),
                    Text('Set a monthly limit', style: TextStyle(color: c.primary, fontSize: 13, fontWeight: FontWeight.w600)),
                  ]),
                ),
              if (top.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(spacing: 14, runSpacing: 6, children: [
                  for (final (i, e) in top.indexed)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: chartPalette[i], shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Text('${e.key} ${money(e.value)}', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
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

/// Asks for the monthly spending limit. An empty box removes it.
Future<void> editBudget(BuildContext context, WidgetRef ref) async {
  final current = ref.read(budgetProvider);
  final ctrl = TextEditingController(text: current == null ? '' : current.round().toString());
  final v = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Monthly spending limit'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('You get a reminder at 80% and when you go over. Leave empty for no limit.'),
        const SizedBox(height: 14),
        TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(prefixText: '₹ ', hintText: '40000'),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Save')),
      ],
    ),
  );
  if (v == null) return;
  await ref.read(budgetProvider.notifier).set(double.tryParse(v.replaceAll(RegExp(r'[^0-9.]'), '')));
}
