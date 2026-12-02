import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../sheets/budget.dart';
import '../../sheets/sheet_table.dart';
import '../../sheets/spend_log.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/sheet_style.dart';
import 'home_screen.dart' show editBudget;

/// One month of spending from your log, row by row.
class MonthReport {
  final double total;
  final Map<String, double> byCategory;
  final List<double> byDay; // index 0 = the 1st
  final List<({String title, DateTime date, double amount, String category})> entries;
  const MonthReport(this.total, this.byCategory, this.byDay, this.entries);

  factory MonthReport.of(SheetTable t, DateTime month) {
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final byDay = List<double>.filled(days, 0);
    final byCat = <String, double>{};
    final entries = <({String title, DateTime date, double amount, String category})>[];
    final tag = t.tagColumn;
    final title = _descriptionColumn(t);
    var total = 0.0;
    for (final r in t.rows) {
      final d = t.dateOf(r);
      final a = t.amountOf(r);
      if (d == null || a == null || d.year != month.year || d.month != month.month) continue;
      total += a;
      byDay[d.day - 1] += a;
      final cat = tag == null ? '' : r.cell(tag.index).trim();
      byCat[cat.isEmpty ? 'Other' : cat] = (byCat[cat.isEmpty ? 'Other' : cat] ?? 0) + a;
      entries.add((title: title == null ? '' : r.cell(title.index).trim(), date: d, amount: a, category: cat));
    }
    return MonthReport(total, byCat, byDay, entries);
  }

  /// The column that says what an expense was ("Description", "Item", …).
  static SheetColumn? _descriptionColumn(SheetTable t) {
    final text = t.columns.where((c) => c.kind == ColumnKind.text && c.choices.isEmpty && !c.formula).toList();
    return text.where((c) => RegExp(r'desc|item|what|note|title|detail|name', caseSensitive: false).hasMatch(c.header)).firstOrNull ??
        text.firstOrNull;
  }
}

/// Where your money went: a month's total, how it compares, the daily
/// pattern, categories and the biggest expenses.
class SpendingScreen extends ConsumerStatefulWidget {
  const SpendingScreen({super.key});

  @override
  ConsumerState<SpendingScreen> createState() => _SpendingScreenState();
}

class _SpendingScreenState extends ConsumerState<SpendingScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final st = ref.watch(spendLogProvider);
    final log = st.value;
    final now = DateTime.now();
    final isThisMonth = _month.year == now.year && _month.month == now.month;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Your spending'),
        actions: [
          if (log != null)
            IconButton(
              tooltip: 'Open the sheet',
              icon: const Icon(Icons.table_chart_outlined),
              onPressed: () => context.push('/sheet/${log.sheetId}?tab=${log.tab.gid}'),
            ),
        ],
      ),
      body: st.isLoading && log == null
          ? const SkeletonList(rows: 5, header: false)
          : log == null
              ? const EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'No spending sheet yet',
                  message: 'Create or connect a spending sheet from Home to see where your money goes.',
                )
              : _body(context, c, log.table, isThisMonth),
    );
  }

  Widget _body(BuildContext context, ColorScheme c, SheetTable t, bool isThisMonth) {
    final r = MonthReport.of(t, _month);
    final prevMonth = DateTime(_month.year, _month.month - 1);
    final prev = MonthReport.of(t, prevMonth);
    final budget = ref.watch(budgetProvider);
    final cats = r.byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final biggest = [...r.entries]..sort((a, b) => b.amount.compareTo(a.amount));
    final diff = r.total - prev.total;

    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
      // Month switcher
      Row(children: [
        IconButton(
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: () => setState(() => _month = prevMonth),
        ),
        Expanded(
          child: Text(DateFormat('MMMM yyyy').format(_month),
              textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right_rounded),
          onPressed: isThisMonth ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
        ),
      ]),
      const SizedBox(height: 4),

      // Total and comparison
      FadeSlideIn(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(isThisMonth ? 'Spent so far' : 'Spent', style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
              CountUp(
                value: r.total.roundToDouble(),
                format: (v) => money(v.roundToDouble()),
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 32, letterSpacing: -.5, fontFeatures: tabular),
              ),
              if (prev.total > 0)
                Row(children: [
                  Icon(diff <= 0 ? Icons.south_east_rounded : Icons.north_east_rounded,
                      size: 16, color: diff <= 0 ? const Color(0xFF22A06B) : c.error),
                  const SizedBox(width: 4),
                  Text(
                    '${money(diff.abs())} ${diff <= 0 ? 'less' : 'more'} than ${DateFormat('MMMM').format(prevMonth)}',
                    style: TextStyle(color: diff <= 0 ? const Color(0xFF22A06B) : c.error, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ]),
              if (budget != null) ...[
                const SizedBox(height: 14),
                AnimatedBar(
                  value: (r.total / budget).clamp(0.0, 1.0),
                  height: 8,
                  color: switch (budgetLevel(r.total, budget)) {
                    100 => c.error,
                    80 => const Color(0xFFE8890C),
                    _ => c.primary,
                  },
                  background: c.onSurface.withValues(alpha: .08),
                ),
                const SizedBox(height: 6),
                Text(
                  r.total <= budget
                      ? '${money(budget - r.total)} left of your ${money(budget)} limit'
                      : '${money(r.total - budget)} over your ${money(budget)} limit',
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextButton.icon(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                    onPressed: () => editBudget(context, ref),
                    icon: const Icon(Icons.flag_outlined, size: 16),
                    label: const Text('Set a monthly limit'),
                  ),
                ),
            ]),
          ),
        ),
      ),

      if (r.entries.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 24),
          child: EmptyState(icon: Icons.receipt_long_outlined, title: 'Nothing logged', message: 'No expenses in this month yet.'),
        )
      else ...[
        // Day by day
        const SectionHeader('Day by day'),
        FadeSlideIn(index: 1, child: Card(child: Padding(padding: const EdgeInsets.fromLTRB(12, 18, 12, 8), child: _DailyChart(r.byDay, today: isThisMonth ? DateTime.now().day - 1 : -1)))),

        // Categories
        const SectionHeader('By category'),
        FadeSlideIn(
          index: 2,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
              child: Column(children: [
                for (final (i, e) in cats.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(children: [
                      Row(children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: chartPalette[i % chartPalette.length], shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        Text(money(e.value), style: TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabular)),
                        SizedBox(
                          width: 46,
                          child: Text('${(e.value / r.total * 100).round()}%',
                              textAlign: TextAlign.right, style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      Row(children: [
                        const SizedBox(width: 20),
                        Expanded(
                          child: AnimatedBar(
                            value: e.value / cats.first.value,
                            height: 4,
                            color: chartPalette[i % chartPalette.length],
                            background: c.onSurface.withValues(alpha: .06),
                          ),
                        ),
                        SizedBox(
                          width: 92,
                          child: _CategoryChange(now: e.value, before: prev.byCategory[e.key] ?? 0),
                        ),
                      ]),
                    ]),
                  ),
              ]),
            ),
          ),
        ),

        // Biggest expenses
        const SectionHeader('Biggest expenses'),
        FadeSlideIn(
          index: 3,
          child: GroupCard(children: [
            for (final e in biggest.take(5))
              ListTile(
                title: Text(e.title.isEmpty ? (e.category.isEmpty ? 'Expense' : e.category) : e.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text([DateFormat('d MMM').format(e.date), if (e.category.isNotEmpty) e.category].join(' · ')),
                trailing: Text(money(e.amount), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, fontFeatures: tabular)),
              ),
          ]),
        ),
      ],
    ]);
  }
}

/// "▲ ₹1,200" or "▼ ₹300" against last month, or "new".
class _CategoryChange extends StatelessWidget {
  final double now;
  final double before;
  const _CategoryChange({required this.now, required this.before});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    if (before == 0) {
      return Text('new', textAlign: TextAlign.right, style: TextStyle(color: c.onSurfaceVariant, fontSize: 11));
    }
    final d = now - before;
    if (d.abs() < 1) return Text('same', textAlign: TextAlign.right, style: TextStyle(color: c.onSurfaceVariant, fontSize: 11));
    final up = d > 0;
    return Text(
      '${up ? '▲' : '▼'} ${money(d.abs())}',
      textAlign: TextAlign.right,
      style: TextStyle(color: up ? c.error : const Color(0xFF22A06B), fontSize: 11, fontWeight: FontWeight.w600),
    );
  }
}

class _DailyChart extends StatelessWidget {
  final List<double> days;
  final int today; // index to highlight, or -1
  const _DailyChart(this.days, {required this.today});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final max = days.fold(0.0, (a, b) => b > a ? b : a);
    return SizedBox(
      height: 150,
      child: BarChart(
        BarChartData(
          maxY: max == 0 ? 1 : max * 1.1,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: const AxisTitles(),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 20,
                getTitlesWidget: (v, _) {
                  final d = v.toInt() + 1;
                  if (d != 1 && d % 5 != 0) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('$d', style: TextStyle(fontSize: 10, color: c.onSurfaceVariant)),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => c.inverseSurface,
              getTooltipItem: (g, _, rod, _) => BarTooltipItem(
                '${g.x + 1}: ${money(rod.toY)}',
                TextStyle(color: c.onInverseSurface, fontWeight: FontWeight.w700, fontSize: 12),
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < days.length; i++)
              BarChartGroupData(x: i, barRods: [
                BarChartRodData(
                  toY: days[i],
                  width: 6,
                  borderRadius: BorderRadius.circular(3),
                  color: i == today ? c.primary : c.primary.withValues(alpha: .45),
                ),
              ]),
          ],
        ),
      ),
    );
  }
}
