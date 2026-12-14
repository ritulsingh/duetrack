import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/store.dart';
import '../../report/month_summary.dart';
import '../../report/report_pdf.dart';
import '../../sheets/budget.dart';
import '../../sheets/google_auth.dart';
import '../../sheets/spend_log.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/sheet_style.dart';

/// A month at a glance: spending, EMIs, what's owed, savings. Shareable as PDF.
class ReportScreen extends ConsumerStatefulWidget {
  final DateTime month;
  const ReportScreen({super.key, required this.month});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  late DateTime _month = DateTime(widget.month.year, widget.month.month);
  bool _sharing = false;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final ledger = ref.watch(ledgerProvider).value;
    final log = ref.watch(spendLogProvider);
    final now = DateTime.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;
    if (ledger == null || (log.isLoading && log.value == null)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Monthly report')),
        body: const SkeletonList(rows: 5, header: false),
      );
    }
    final s = buildMonthSummary(ledger, log.value?.table, _month, budget: ref.watch(budgetProvider));
    final title = DateFormat('MMMM yyyy').format(_month);
    final diff = s.spent - s.prevSpent;

    Widget stat(IconData icon, String label, String value, String hint) => Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: c.primary),
              const SizedBox(height: 8),
              Text(label, style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, fontFeatures: tabular),
                ),
              ),
              Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Monthly report'),
        actions: [
          IconButton(
            tooltip: 'Share as PDF',
            icon: _sharing
                ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.ios_share_rounded),
            onPressed: _sharing
                ? null
                : () async {
                    setState(() => _sharing = true);
                    try {
                      await shareReportPdf(s, name: ref.read(googleAuthProvider).profile?.name);
                    } catch (e) {
                      if (context.mounted) showError(context, e);
                    } finally {
                      if (mounted) setState(() => _sharing = false);
                    }
                  },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
              ),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: isCurrent ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
              ),
            ],
          ),
          FadeSlideIn(
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: const LinearGradient(
                  colors: [brand, brandAccent],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(isCurrent ? 'Spent so far' : 'You spent', style: const TextStyle(color: Colors.white70)),
                  CountUp(
                    value: s.spent.roundToDouble(),
                    format: (v) => money(v.roundToDouble()),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                    ),
                  ),
                  if (s.prevSpent > 0 && !isCurrent)
                    Text(
                      '${money(diff.abs())} ${diff <= 0 ? 'less' : 'more'} than ${DateFormat('MMMM').format(DateTime(_month.year, _month.month - 1))}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    '${money(s.perDay)} a day · spent on ${s.days} days',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FadeSlideIn(
            index: 1,
            child: Row(
              children: [
                stat(
                  Icons.check_circle_outline_rounded,
                  'EMIs paid',
                  money(s.emiPaid),
                  '${s.emiCount} ${s.emiCount == 1 ? 'payment' : 'payments'} in DueTrack',
                ),
                const SizedBox(width: 10),
                stat(Icons.account_balance_outlined, 'Still owed', money(s.stillOwed), 'on all loans, today'),
              ],
            ),
          ),
          if (s.sheetEmi > 0 && (s.sheetEmi - s.emiPaid).abs() >= 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 16, color: c.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Your sheet has ${money(s.sheetEmi)} under EMI this month. '
                      'DueTrack only counts EMIs of the loans it tracks and marks paid.',
                      style: TextStyle(color: c.onSurfaceVariant, fontSize: 12.5, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          if (s.budget != null || s.goalsTarget > 0) ...[
            const SizedBox(height: 10),
            FadeSlideIn(
              index: 2,
              child: Row(
                children: [
                  if (s.budget != null)
                    stat(
                      Icons.flag_outlined,
                      'Spending limit',
                      money(s.budget!),
                      s.spent <= s.budget!
                          ? '${money(s.budget! - s.spent)} under'
                          : '${money(s.spent - s.budget!)} over',
                    ),
                  if (s.budget != null && s.goalsTarget > 0) const SizedBox(width: 10),
                  if (s.goalsTarget > 0)
                    stat(Icons.savings_outlined, 'Savings goals', money(s.goalsSaved), 'of ${money(s.goalsTarget)}'),
                ],
              ),
            ),
          ],
          if (s.categories.isNotEmpty) ...[
            const SectionHeader('Where it went'),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Column(
                  children: [
                    for (final (i, e) in s.categories.take(6).indexed)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w600)),
                                ),
                                Text(
                                  '${money(e.value)}  ',
                                  style: TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabular),
                                ),
                                Text(
                                  '${(e.value / s.spent * 100).round()}%',
                                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            AnimatedBar(
                              value: e.value / s.categories.first.value,
                              height: 5,
                              color: chartPalette[i % chartPalette.length],
                              background: c.onSurface.withValues(alpha: .06),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (s.biggest.isNotEmpty) ...[
            const SectionHeader('Biggest expenses'),
            GroupCard(
              children: [
                for (final e in s.biggest)
                  ListTile(
                    title: Text(
                      e.title.isEmpty ? (e.category.isEmpty ? 'Expense' : e.category) : e.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      [DateFormat('d MMM').format(e.date), if (e.category.isNotEmpty) e.category].join(' · '),
                    ),
                    trailing: Text(
                      money(e.amount),
                      style: TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabular),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: _sharing ? null : () => shareReportPdf(s, name: ref.read(googleAuthProvider).profile?.name),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text('Share $title as PDF'),
          ),
        ],
      ),
    );
  }
}
