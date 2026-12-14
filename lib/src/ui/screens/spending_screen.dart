import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../sheets/budget.dart';
import '../../sheets/sheet_cache.dart';
import '../../sheets/sheet_table.dart';
import '../../sheets/sheets_store.dart';
import '../../sheets/spend_log.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/sheet_style.dart';
import 'home_screen.dart' show editBudget;

/// One expense, with the sheet row it lives on.
typedef Expense = ({int row, String title, DateTime date, double amount, String category});

/// One month of spending from your log, row by row.
class MonthReport {
  final double total;
  final Map<String, double> byCategory;
  final List<double> byDay; // index 0 = the 1st
  final List<Expense> entries;
  const MonthReport(this.total, this.byCategory, this.byDay, this.entries);

  factory MonthReport.of(SheetTable t, DateTime month) {
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final byDay = List<double>.filled(days, 0);
    final byCat = <String, double>{};
    final entries = <Expense>[];
    final tag = t.tagColumn;
    final title = descriptionColumnOf(t);
    var total = 0.0;
    for (final r in t.rows) {
      final d = t.dateOf(r);
      final a = t.amountOf(r);
      if (d == null || a == null || d.year != month.year || d.month != month.month) continue;
      total += a;
      byDay[d.day - 1] += a;
      final cat = tag == null ? '' : r.cell(tag.index).trim();
      byCat[cat.isEmpty ? 'Other' : cat] = (byCat[cat.isEmpty ? 'Other' : cat] ?? 0) + a;
      entries.add((
        row: r.number,
        title: title == null ? '' : r.cell(title.index).trim(),
        date: d,
        amount: a,
        category: cat,
      ));
    }
    return MonthReport(total, byCat, byDay, entries);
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
  bool _searching = false;
  bool _showAll = false;
  String _query = '';

  /// Opens the expense's row to change or delete it.
  void _open(Expense e) {
    final log = ref.read(spendLogProvider).value;
    if (log == null) return;
    final q = {'tab': log.tab.title, 'gid': '${log.tab.gid}', 'row': '${e.row}'};
    context.push(Uri(path: '/sheet/${log.sheetId}/row', queryParameters: q).toString());
  }

  /// Expenses grouped by day, newest day first.
  static List<List<Expense>> _byDay(List<Expense> all) {
    final days = <DateTime, List<Expense>>{};
    for (final e in all) {
      days.putIfAbsent(DateUtils.dateOnly(e.date), () => []).add(e);
    }
    final keys = days.keys.toList()..sort((a, b) => b.compareTo(a));
    return [for (final k in keys) days[k]!.reversed.toList()];
  }

  static String _dayLabel(DateTime d) {
    final today = DateUtils.dateOnly(DateTime.now());
    if (d == today) return 'Today';
    if (d == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return DateFormat('EEEE, d MMM').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final st = ref.watch(spendLogProvider);
    final log = st.value;
    final now = DateTime.now();
    final isThisMonth = _month.year == now.year && _month.month == now.month;

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _query = v.trim()),
                style: const TextStyle(fontSize: 18),
                decoration: const InputDecoration(
                  hintText: 'Search, e.g. Amazon',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              )
            : const Text('Your spending'),
        actions: [
          if (log != null)
            IconButton(
              tooltip: _searching ? 'Close search' : 'Search',
              icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
              onPressed: () => setState(() {
                _searching = !_searching;
                _query = '';
              }),
            ),
          if (log != null && !_searching)
            IconButton(
              tooltip: 'Monthly report',
              icon: const Icon(Icons.summarize_outlined),
              onPressed: () => context.push('/report?month=${DateFormat('yyyy-MM').format(_month)}'),
            ),
          if (log != null && !_searching)
            IconButton(
              tooltip: 'Open the sheet',
              icon: const Icon(Icons.table_chart_outlined),
              onPressed: () => context.push('/sheet/${log.sheetId}?tab=${log.tab.gid}'),
            ),
        ],
      ),
      body: st.isLoading && log == null
          ? const SkeletonList(rows: 5, header: false)
          : log == null && st.hasError
          ? Center(
              child: ErrorState(
                title: "Couldn't load your spending",
                error: st.error!,
                onRetry: () => refreshSheets(ref),
              ),
            )
          : log == null
          ? const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No spending sheet yet',
              message: 'Create or connect a spending sheet from Home to see where your money goes.',
            )
          : _query.isNotEmpty
          ? _results(c, log.table)
          : _body(context, c, log.table, isThisMonth),
    );
  }

  /// Every expense (any month) whose description or category matches.
  Widget _results(ColorScheme c, SheetTable t) {
    final q = _query.toLowerCase();
    final desc = descriptionColumnOf(t), tag = t.tagColumn;
    final hits = <Expense>[];
    for (final r in t.rows) {
      final d = t.dateOf(r), a = t.amountOf(r);
      if (d == null || a == null) continue;
      final title = desc == null ? '' : r.cell(desc.index).trim();
      final cat = tag == null ? '' : r.cell(tag.index).trim();
      if (title.toLowerCase().contains(q) || cat.toLowerCase().contains(q)) {
        hits.add((row: r.number, title: title, date: d, amount: a, category: cat));
      }
    }
    hits.sort((a, b) => b.date.compareTo(a.date));
    final total = hits.fold(0.0, (s, h) => s + h.amount);
    if (hits.isEmpty) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: 'Nothing found',
        message: 'No expenses match "$_query".',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${hits.length} ${hits.length == 1 ? 'expense' : 'expenses'}',
                        style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                      ),
                      Text(
                        money(total),
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 26, fontFeatures: tabular),
                      ),
                    ],
                  ),
                ),
                Text(
                  'since ${DateFormat('MMM yyyy').format(hits.last.date)}',
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        GroupCard(children: [for (final h in hits.take(200)) _ExpenseTile(h, onTap: () => _open(h), showYear: true)]),
      ],
    );
  }

  Widget _body(BuildContext context, ColorScheme c, SheetTable t, bool isThisMonth) {
    final r = MonthReport.of(t, _month);
    final prevMonth = DateTime(_month.year, _month.month - 1);
    final prev = MonthReport.of(t, prevMonth);
    final budget = ref.watch(budgetProvider);
    final cats = r.byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final biggest = [...r.entries]..sort((a, b) => b.amount.compareTo(a.amount));
    // This month is compared with last month up to the same date, so the
    // 2nd of the month isn't measured against a whole month.
    final day = DateTime.now().day;
    final prevSoFar = isThisMonth
        ? prev.entries.where((e) => e.date.day <= day).fold(0.0, (s, e) => s + e.amount)
        : prev.total;
    final diff = r.total - prevSoFar;

    final sync = ref.watch(sheetSyncProvider);
    final updated = sync.offline ? 'Offline · showing saved data' : updatedLabel(sync.updatedAt);
    return RefreshIndicator(
      onRefresh: () => refreshSheets(ref),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          // Month switcher
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () => setState(() {
                  _month = prevMonth;
                  _showAll = false;
                }),
              ),
              Expanded(
                child: Text(
                  DateFormat('MMMM yyyy').format(_month),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: isThisMonth
                    ? null
                    : () => setState(() {
                        _month = DateTime(_month.year, _month.month + 1);
                        _showAll = false;
                      }),
              ),
            ],
          ),
          if (updated.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                updated,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
              ),
            ),

          // Total and comparison
          FadeSlideIn(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isThisMonth ? 'Spent so far' : 'Spent',
                      style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                    ),
                    CountUp(
                      value: r.total.roundToDouble(),
                      format: (v) => money(v.roundToDouble()),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 32,
                        letterSpacing: -.5,
                        fontFeatures: tabular,
                      ),
                    ),
                    if (prevSoFar > 0)
                      Row(
                        children: [
                          Icon(
                            diff <= 0 ? Icons.south_east_rounded : Icons.north_east_rounded,
                            size: 16,
                            color: diff <= 0 ? const Color(0xFF22A06B) : c.error,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${money(diff.abs())} ${diff <= 0 ? 'less' : 'more'} than ${DateFormat('MMMM').format(prevMonth)}${isThisMonth ? ' by the ${_ordinal(day)}' : ''}',
                            style: TextStyle(
                              color: diff <= 0 ? const Color(0xFF22A06B) : c.error,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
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
                  ],
                ),
              ),
            ),
          ),

          if (r.entries.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'Nothing logged',
                message: 'No expenses in this month yet.',
              ),
            )
          else ...[
            // Day by day
            const SectionHeader('Day by day'),
            FadeSlideIn(
              index: 1,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
                  child: _DailyChart(r.byDay, today: isThisMonth ? DateTime.now().day - 1 : -1),
                ),
              ),
            ),

            // Categories
            const SectionHeader('By category'),
            FadeSlideIn(
              index: 2,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                  child: Column(
                    children: [
                      for (final (i, e) in cats.indexed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: chartPalette[i % chartPalette.length],
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  ),
                                  Text(
                                    money(e.value),
                                    style: TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabular),
                                  ),
                                  SizedBox(
                                    width: 46,
                                    child: Text(
                                      '${(e.value / r.total * 100).round()}%',
                                      textAlign: TextAlign.right,
                                      style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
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
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // Biggest expenses
            const SectionHeader('Biggest expenses'),
            FadeSlideIn(
              index: 3,
              child: GroupCard(children: [for (final e in biggest.take(5)) _ExpenseTile(e, onTap: () => _open(e))]),
            ),

            // Every expense, newest first, tap to fix or delete
            SectionHeader(
              'All expenses',
              trailing: Text(
                '${r.entries.length}',
                style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.w600),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10, left: 4),
              child: Text('Tap one to change or delete it.', style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
            ),
            for (final day in _byDay(r.entries).take(_showAll ? 999 : 7)) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _dayLabel(day.first.date),
                        style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                    Text(
                      money(day.fold(0.0, (s, e) => s + e.amount)),
                      style: TextStyle(
                        color: c.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        fontFeatures: tabular,
                      ),
                    ),
                  ],
                ),
              ),
              GroupCard(children: [for (final e in day) _ExpenseTile(e, onTap: () => _open(e), showDate: false)]),
            ],
            if (!_showAll && _byDay(r.entries).length > 7)
              Center(
                child: TextButton(
                  onPressed: () => setState(() => _showAll = true),
                  child: Text('Show all ${r.entries.length} expenses'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// An expense row: what, when and category, and the amount.
class _ExpenseTile extends StatelessWidget {
  final Expense e;
  final VoidCallback onTap;
  final bool showDate;
  final bool showYear;
  const _ExpenseTile(this.e, {required this.onTap, this.showDate = true, this.showYear = false});

  @override
  Widget build(BuildContext context) {
    final sub = [
      if (showDate) DateFormat(showYear ? 'd MMM yyyy' : 'd MMM').format(e.date),
      if (e.category.isNotEmpty) e.category,
    ].join(' · ');
    return ListTile(
      onTap: onTap,
      title: Text(
        e.title.isEmpty ? (e.category.isEmpty ? 'Expense' : e.category) : e.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: sub.isEmpty ? null : Text(sub),
      trailing: Text(
        money(e.amount),
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, fontFeatures: tabular),
      ),
    );
  }
}

String _ordinal(int d) {
  if (d >= 11 && d <= 13) return '${d}th';
  return switch (d % 10) {
    1 => '${d}st',
    2 => '${d}nd',
    3 => '${d}rd',
    _ => '${d}th',
  };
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
      return Text(
        'new',
        textAlign: TextAlign.right,
        style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
      );
    }
    final d = now - before;
    if (d.abs() < 1) {
      return Text(
        'same',
        textAlign: TextAlign.right,
        style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
      );
    }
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
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: days[i],
                    width: 6,
                    borderRadius: BorderRadius.circular(3),
                    color: i == today ? c.primary : c.primary.withValues(alpha: .45),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
