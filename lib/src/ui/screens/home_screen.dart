import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../../sheets/budget.dart';
import '../../sheets/google_auth.dart';
import '../../sheets/sheet_cache.dart';
import '../../sheets/sheets_store.dart';
import '../../sheets/spend_log.dart';
import '../theme.dart';
import '../widgets/cashflow_card.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/sheet_style.dart';
import '../widgets/spend_setup.dart';
import '../widgets/sync_banner.dart';
import '../widgets/home_layout.dart';
import 'diary_screen.dart';
import 'goals_screen.dart';
import 'gym_screen.dart';
import 'sms_screen.dart';
import 'today_screen.dart';
import '../widgets/loan_wallet.dart';
import '../widgets/profile_button.dart';
import '../widgets/tip.dart';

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
          IconButton(
            tooltip: 'Customize Home',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => showHomeLayoutSheet(context),
          ),
          const ProfileButton(),
        ],
      ),
      body: LedgerView(
        builder: (context, ledger) {
          final layout = ref.watch(homeLayoutProvider).where((s) => s.on).toList();
          Widget section(String id, int i) => switch (id) {
            'summary' => FadeSlideIn(
              index: i,
              child: _Hero(ledger: ledger),
            ),
            'spending' => const Column(children: [_ReportReady(), TodayHomeCard(), SmsHomeCard(), _Spending()]),
            'cashflow' => CashFlowCard(ledger: ledger),
            'goals' => GoalsHomeSection(ledger: ledger),
            'gym' => GymHomeSection(ledger: ledger),
            'briefing' => FadeSlideIn(
              index: i,
              child: BriefingCard(ledger: ledger),
            ),
            _ => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader('Your loans', trailing: _link('Calendar', () => context.push('/calendar'))),
                if (ledger.accounts.isEmpty)
                  const EmptyState(
                    icon: Icons.account_balance_outlined,
                    title: 'No loans yet',
                    message: 'Tap + below to add a loan, or import your loans from a sheet in Profile.',
                  )
                else ...[
                  const Tip(
                    'wallet',
                    'Tap the front card for actions. Swipe it left or right to flip through your loans.',
                  ),
                  FadeSlideIn(
                    index: i,
                    child: LoanWallet(ledger: ledger),
                  ),
                ],
              ],
            ),
          };
          return RefreshIndicator(
            onRefresh: () => refreshSheets(ref),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
              children: [
                const SyncBanner(),
                const WrappedPopup(),
                for (final (i, s) in layout.indexed) section(s.id, i),
                if (layout.isEmpty)
                  EmptyState(
                    icon: Icons.tune_rounded,
                    title: 'Home is empty',
                    message: 'Everything is switched off. Tap the sliders icon at the top to choose what to show.',
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _link(String text, VoidCallback onTap) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
    child: Text(text),
  );
}

/// This month's number, the next payment, and underneath the bigger
/// picture: everything left and when it all ends.
class _Hero extends StatelessWidget {
  final Ledger ledger;
  const _Hero({required this.ledger});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);
    final start = DateTime(now.year, now.month);
    final end = DateTime(now.year, now.month + 1);
    final monthDues = ledger.dues
        .where((d) => d.title != 'Paid before DueTrack' && !d.dueDate.isBefore(start) && d.dueDate.isBefore(end))
        .toList();
    final total = monthDues.fold(0.0, (s, d) => s + d.amount);
    final paid = monthDues.fold(0.0, (s, d) => s + (d.amount - ledger.remainingFor(d)));
    final paidCount = monthDues.where(ledger.isPaid).length;
    final left = ledger.leftThisMonth();
    final progress = total == 0 ? 0.0 : (paid / total).clamp(0.0, 1.0);
    final open = ledger.openDues.where((d) => d.title != 'Paid before DueTrack').toList();
    final next = open.firstOrNull;
    final allLeft = ledger.totalOutstanding;
    final allTotal = ledger.dues.fold(0.0, (s, d) => s + d.amount);
    final allProgress = allTotal == 0 ? 0.0 : ((allTotal - allLeft) / allTotal).clamp(0.0, 1.0);
    final freeBy = open.isEmpty ? null : open.last.dueDate;
    final months = freeBy == null ? 0 : (freeBy.difference(today).inDays / 30.4).round();
    final monthName = DateFormat('MMMM').format(now);

    const fg = Colors.white;
    final soft = fg.withValues(alpha: .75);
    Widget fact(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: soft, fontSize: 12)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 15, fontFeatures: tabular),
          ),
        ],
      ),
    );

    Widget? nextTile;
    if (next != null) {
      final late = DateUtils.dateOnly(next.dueDate).isBefore(today);
      final name = ledger.account(next.accountId)?.name ?? next.title;
      nextTile = Material(
        color: fg.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.push('/due/${next.id}'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: late ? const Color(0xFFFF8A80) : fg.withValues(alpha: .22),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(late ? Icons.priority_high_rounded : Icons.event_rounded, size: 18, color: fg),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Next · $name',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: fg, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        dueWhen(next.dueDate),
                        style: TextStyle(
                          color: late ? const Color(0xFFFFCDD2) : soft,
                          fontSize: 12,
                          fontWeight: late ? FontWeight.w700 : null,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  money(ledger.remainingFor(next)),
                  style: const TextStyle(color: fg, fontWeight: FontWeight.w800, fontFeatures: tabular),
                ),
                const Icon(Icons.chevron_right_rounded, color: fg),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [brand, brandAccent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [BoxShadow(color: brand.withValues(alpha: .25), blurRadius: 24, offset: const Offset(0, 10))],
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
                    Text(
                      left < .01 && total > 0 ? '$monthName is all paid 🎉' : 'Left to pay in $monthName',
                      style: TextStyle(color: soft),
                    ),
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
                      total == 0
                          ? 'Nothing due this month'
                          : '$paidCount of ${monthDues.length} EMIs paid',
                      style: TextStyle(color: soft, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ProgressRing(
                value: progress,
                size: 72,
                stroke: 7,
                color: fg,
                track: fg.withValues(alpha: .22),
                child: Text(
                  '${(progress * 100).round()}%',
                  style: const TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
            ],
          ),
          if (nextTile != null) ...[const SizedBox(height: 14), nextTile],
          if (freeBy != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                fact('Left on all loans', money(allLeft.roundToDouble())),
                fact('Debt-free', '${DateFormat('MMM yyyy').format(freeBy)} · ${months}m'),
              ],
            ),
            const SizedBox(height: 10),
            AnimatedBar(value: allProgress, height: 6, color: fg, background: fg.withValues(alpha: .22)),
            const SizedBox(height: 6),
            Text(
              '${(allProgress * 100).round()}% of all your loans paid off',
              style: TextStyle(color: soft, fontSize: 12),
            ),
          ],
        ],
      ),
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
    if (log == null && st.hasError && !st.isLoading) {
      return Card(
        margin: const EdgeInsets.only(top: 12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Row(
            children: [
              Icon(Icons.cloud_off_rounded, color: Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("Couldn't load your spending", style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      friendlyError(st.error!),
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
                    ),
                  ],
                ),
              ),
              TextButton(onPressed: () => refreshSheets(ref), child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    if (log == null) {
      // Loaded and nothing found: offer to set one up, unless put away.
      final none = st.hasValue && !st.isLoading;
      return none && !ref.watch(spendSetupHiddenProvider)
          ? const SpendSetupCard(dismissible: true)
          : const SizedBox.shrink();
    }
    final c = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final s = monthSpend(log.table, now);
    // The full total; the EMI part is shown split out underneath.
    final spent = s.month;
    final everyday = s.month - s.emi;
    final budget = ref.watch(budgetProvider);
    if (budget != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => warnIfOverBudget(spent, budget, now));
    }
    final top = s.top.where((e) => !RegExp(r'\bemi|loan', caseSensitive: false).hasMatch(e.key)).take(3).toList();
    final sync = ref.watch(sheetSyncProvider);
    final updated = sync.offline ? 'Offline · saved data' : updatedLabel(sync.updatedAt);

    Widget budgetBar(double b) {
      final level = budgetLevel(spent, b);
      final tone = switch (level) {
        100 => c.error,
        80 => const Color(0xFFE8890C),
        _ => c.primary,
      };
      final left = b - spent;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedBar(
            value: (spent / b).clamp(0.0, 1.0),
            height: 8,
            color: tone,
            background: c.onSurface.withValues(alpha: .08),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                left >= 0 ? '${money(left)} left of ${money(b)}' : '${money(-left)} over your ${money(b)} limit',
                style: TextStyle(
                  color: level == 0 ? c.onSurfaceVariant : tone,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => editBudget(context, ref),
                child: Text(
                  'Change',
                  style: TextStyle(color: c.primary, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      );
    }

    // Like-for-like: this month so far against last month up to the same day.
    final change = s.lastToDate > 0 ? (spent - s.lastToDate) / s.lastToDate : null;
    final up = (change ?? 0) > 0;
    final emiColor = const Color(0xFFE8890C);
    final emiShare = spent <= 0 ? 0.0 : (s.emi / spent).clamp(0.0, 1.0);
    Widget legend(Color color, String label, double v) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
        const SizedBox(width: 4),
        Text(money(v), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      ],
    );

    return FadeSlideIn(
      index: 1,
      child: Column(
        children: [
          const SizedBox(height: 12),
          const Tip(
            'spending',
            'Tap this card to see where your money went. Pull down anywhere to refresh.',
            margin: EdgeInsets.zero,
          ),
          Card(
            margin: const EdgeInsets.only(top: 10),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => context.push('/spending'),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Spent in ${DateFormat('MMMM').format(now)}',
                                style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: CountUp(
                                  value: spent.roundToDouble(),
                                  format: (v) => money(v.roundToDouble()),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 28,
                                    letterSpacing: -.5,
                                    fontFeatures: tabular,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          onPressed: () => context.push('/quick-add'),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (change != null)
                          _Pill(
                            icon: up ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                            text:
                                '${(change.abs() * 100).round()}% ${up ? 'more' : 'less'} than ${DateFormat('MMM').format(DateTime(now.year, now.month - 1))} so far',
                            color: up ? c.error : const Color(0xFF22A06B),
                          ),
                        if (s.today > 0) _Pill(icon: Icons.today_rounded, text: '${money(s.today)} today', color: c.primary),
                      ],
                    ),
                    if (s.emi > 0) ...[
                      const SizedBox(height: 14),
                      // Everyday vs EMIs in one bar.
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: SizedBox(
                          height: 10,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(end: emiShare),
                            duration: Motion.slow,
                            curve: Motion.curve,
                            builder: (_, v, _) => Row(
                              children: [
                                Expanded(
                                  flex: ((1 - v) * 1000).round().clamp(1, 1000),
                                  child: Container(color: c.primary),
                                ),
                                const SizedBox(width: 2),
                                Expanded(
                                  flex: (v * 1000).round().clamp(1, 1000),
                                  child: Container(color: emiColor),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 16,
                        runSpacing: 4,
                        children: [legend(c.primary, 'Everyday', everyday), legend(emiColor, 'EMIs', s.emi)],
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (budget != null)
                      budgetBar(budget)
                    else
                      GestureDetector(
                        onTap: () => editBudget(context, ref),
                        child: Row(
                          children: [
                            Icon(Icons.flag_outlined, size: 16, color: c.primary),
                            const SizedBox(width: 6),
                            Text(
                              'Set a monthly limit',
                              style: TextStyle(color: c.primary, fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    if (top.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('Top this month', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final (i, e) in top.indexed)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: chartPalette[i].withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(text: '${e.key} '),
                                    TextSpan(
                                      text: money(e.value),
                                      style: const TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                                style: TextStyle(fontSize: 12, color: c.onSurface),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (updated.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        updated,
                        style: TextStyle(color: c.onSurfaceVariant.withValues(alpha: .7), fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small coloured label with an icon.
class _Pill extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _Pill({required this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

/// Asks for the monthly spending limit. An empty box removes it.
Future<void> editBudget(BuildContext context, WidgetRef ref) async {
  final current = ref.read(budgetProvider);
  final ctrl = TextEditingController(text: current == null ? '' : current.round().toString());
  final v = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Monthly spending limit'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('You get a reminder at 80% and when you go over. Leave empty for no limit.'),
          const SizedBox(height: 14),
          TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(prefixText: '₹ ', hintText: '40000'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Save')),
      ],
    ),
  );
  if (v == null) return;
  await ref.read(budgetProvider.notifier).set(double.tryParse(v.replaceAll(RegExp(r'[^0-9.]'), '')));
}

/// In the first week of a month: last month's report is ready.
class _ReportReady extends ConsumerWidget {
  const _ReportReady();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    if (now.day > 7) return const SizedBox.shrink();
    final last = DateTime(now.year, now.month - 1);
    final id = 'report-${DateFormat('yyyy-MM').format(last)}';
    final seen = ref.watch(seenTipsProvider);
    if (seen == null || seen.contains(id)) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: c.primaryContainer,
          child: Icon(Icons.summarize_outlined, color: c.onPrimaryContainer),
        ),
        title: Text(
          'Your ${DateFormat('MMMM').format(last)} report is ready',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: const Text('Where your money went, EMIs paid, what\'s left'),
        trailing: IconButton(
          tooltip: 'Hide',
          icon: const Icon(Icons.close_rounded, size: 18),
          onPressed: () => ref.read(seenTipsProvider.notifier).dismiss(id),
        ),
        onTap: () => context.push('/report?month=${DateFormat('yyyy-MM').format(last)}'),
      ),
    );
  }
}

