import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';

import '../../sheets/sheet_table.dart';
import '../../sheets/sheets_api.dart';
import '../../sheets/sheets_store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/sheet_style.dart';
import '../widgets/sync_banner.dart';
import '../widgets/tab_picker.dart';

/// One spreadsheet: tab switcher on top, that tab's entries below.
class SheetViewScreen extends ConsumerStatefulWidget {
  final String id;

  /// Tab (gid) to open first, e.g. from a shortcut on the Sheets screen.
  final int? initialTab;
  const SheetViewScreen({super.key, required this.id, this.initialTab});

  @override
  ConsumerState<SheetViewScreen> createState() => _SheetViewScreenState();
}

class _SheetViewScreenState extends ConsumerState<SheetViewScreen> {
  TabInfo? _tab;
  String _query = '';
  bool _newestFirst = true;
  bool _searching = false;

  TabKey _key(TabInfo t) => (id: widget.id, tab: t.title, gid: t.gid);

  String _rowPath(int? row) {
    final t = _tab!;
    final q = {'tab': t.title, 'gid': '${t.gid}', 'row': ?row?.toString()};
    return Uri(path: '/sheet/${widget.id}/row', queryParameters: q).toString();
  }

  Future<void> _chooseTabs(SpreadsheetInfo info) async {
    final store = ref.read(connectedSheetsProvider.notifier);
    final current = store.byId(widget.id)?.tabs ?? [for (final t in info.tabs) t.gid];
    final pick = await pickTabs(context, info: info, initial: current, action: 'Save');
    if (pick == null) return;
    if (store.byId(widget.id) == null) {
      await store.save(info, pick.tabs);
    } else {
      await store.setTabs(widget.id, pick.tabs);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(spreadsheetInfoProvider(widget.id));
    final canWrite = ref.watch(sheetSourceProvider).canWrite;
    final table = _tab == null ? null : ref.watch(sheetTableProvider(_key(_tab!))).value;
    final c = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: _searching
            ? TextField(
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Search', filled: false, border: InputBorder.none),
                onChanged: (v) => setState(() => _query = v),
              )
            : Text(
                info.value?.title ?? 'Sheet',
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
        actions: [
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              _query = '';
            }),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              switch (v) {
                case 'sort':
                  setState(() => _newestFirst = !_newestFirst);
                case 'tabs':
                  if (info.value != null) _chooseTabs(info.value!);
                case 'refresh':
                  ref.invalidate(spreadsheetInfoProvider(widget.id));
                  if (_tab != null) ref.invalidate(sheetTableProvider(_key(_tab!)));
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'sort',
                child: ListTile(
                  leading: Icon(_newestFirst ? Icons.arrow_upward : Icons.arrow_downward),
                  title: Text(_newestFirst ? 'Oldest first' : 'Newest first'),
                ),
              ),
              if ((info.value?.tabs.length ?? 0) > 1)
                const PopupMenuItem(
                  value: 'tabs',
                  child: ListTile(leading: Icon(Icons.checklist_rounded), title: Text('Choose tabs')),
                ),
              const PopupMenuItem(
                value: 'refresh',
                child: ListTile(leading: Icon(Icons.refresh), title: Text('Refresh')),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: _tab != null && canWrite && table != null && canAddRows(table)
          ? FloatingActionButton.extended(
              heroTag: null,
              onPressed: () => context.push(_rowPath(table.isGrid ? _todayRow(table) : null)),
              icon: Icon(table.isGrid ? Icons.edit_calendar : Icons.add),
              label: Text(table.isGrid ? 'Log today' : 'Add'),
            )
          : null,
      body: info.when(
        loading: () => const SkeletonList(rows: 8),
        error: (e, _) => Center(
          child: ErrorState(title: 'Could not open this sheet', error: e, onRetry: () => refreshSheets(ref)),
        ),
        data: (info) {
          final saved = ref.watch(connectedSheetsProvider).value?.where((s) => s.id == widget.id).firstOrNull;
          final visible = saved?.visibleTabs(info.tabs) ?? info.tabs;
          final tab =
              visible.where((t) => t.gid == (_tab?.gid ?? widget.initialTab)).firstOrNull ?? visible.firstOrNull;
          if (tab?.gid != _tab?.gid) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _tab = tab);
            });
          }
          return Column(
            children: [
              const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: SyncBanner()),
              if (visible.length > 1)
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      for (final t in visible)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(t.title),
                            showCheckmark: false,
                            selected: t.gid == tab?.gid,
                            onSelected: (_) => setState(() {
                              _tab = t;
                              _query = '';
                            }),
                          ),
                        ),
                    ],
                  ),
                ),
              if (!canWrite)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: c.secondaryContainer, borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    children: [
                      Icon(Icons.visibility_outlined, size: 18, color: c.onSecondaryContainer),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'View only. Sign in on the Sheets tab to add and edit.',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              if (tab != null) Expanded(child: _tabBody(tab)),
            ],
          );
        },
      ),
    );
  }

  /// Today's row in a daily grid, else the next free row.
  int? _todayRow(SheetTable t) {
    final now = DateTime.now();
    return t.rows
        .where((r) {
          final d = t.dateOf(r);
          return d != null && d.year == now.year && d.month == now.month && d.day == now.day;
        })
        .firstOrNull
        ?.number;
  }

  Widget _tabBody(TabInfo tab) {
    final table = ref.watch(sheetTableProvider(_key(tab)));
    return table.when(
      loading: () => const SkeletonList(rows: 8),
      error: (e, _) => Center(
        child: ErrorState(
          title: 'Could not load ${tab.title}',
          error: e,
          onRetry: () => refreshSheets(ref, tab: _key(tab)),
        ),
      ),
      data: (t) {
        if (t.columns.isEmpty) return const EmptyState(icon: Icons.table_rows_outlined, title: 'This tab looks empty.');
        final q = _query.toLowerCase();
        var rows = t.rows.where((r) => q.isEmpty || r.cells.any((c) => c.toLowerCase().contains(q))).toList();
        if (_newestFirst) rows = rows.reversed.toList();
        return RefreshIndicator(
          onRefresh: () => ref.refresh(sheetTableProvider(_key(tab)).future),
          child: t.isGrid
              ? _GridDays(table: t, rows: rows, onOpen: (r) => context.push(_rowPath(r.number)))
              : _isLog(t)
              ? _Entries(table: t, rows: rows, onOpen: (r) => context.push(_rowPath(r.number)))
              : _Records(table: t, rows: rows, onOpen: (r) => context.push(_rowPath(r.number))),
        );
      },
    );
  }
}

/// A log has a real date and an amount you type in (like SpendyLog). Other
/// tabs (summaries, trackers) are shown as records instead.
bool _isLog(SheetTable t) => t.amountColumn != null && t.dateColumn != null && !t.dateColumn!.isMonthOnly;

/// Whether new rows make sense: enough columns you fill in yourself.
bool canAddRows(SheetTable t) => t.isGrid || t.writableColumns.where((c) => !c.prefilled && !c.isMonthOnly).length >= 2;

// ---------------------------------------------------------------------------
// Records (summary tables like Monthly Summary, trackers like Loan Track)

class _Records extends StatelessWidget {
  final SheetTable table;
  final List<SheetRow> rows;
  final ValueChanged<SheetRow> onOpen;
  const _Records({required this.table, required this.rows, required this.onOpen});

  static bool _blank(String v) {
    final t = v.trim();
    return t.isEmpty || t == '-' || t == '—' || cleanNumber(t) == '0' || cleanNumber(t) == '0.0';
  }

  @override
  Widget build(BuildContext context) {
    final t = table;
    final title = t.columns.first;
    // The main figure: the first mostly-numeric column after the title.
    SheetColumn? head;
    for (final c in t.columns.skip(1)) {
      final vals = t.rows.map((r) => r.cell(c.index)).where((v) => !_blank(v)).toList();
      if (vals.isNotEmpty && vals.where((v) => cleanNumber(v) != null).length * 10 >= vals.length * 7) {
        head = c;
        break;
      }
    }
    final realRows = rows.where((r) => !r.cell(title.index).toLowerCase().startsWith('total')).toList();
    final symbol = head == null ? '' : currencyOf(t.rows.map((r) => r.cell(head!.index)));
    final chronological = t.rows.where((r) => !r.cell(title.index).toLowerCase().startsWith('total')).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
      children: [
        if (head != null && chronological.length >= 3)
          FadeSlideIn(
            child: _RecordChart(table: t, rows: chronological, title: title, head: head, symbol: symbol),
          ),
        for (final (i, r) in realRows.indexed)
          FadeSlideIn(
            index: i + 1,
            child: Pressable(
              child: _RecordCard(table: t, row: r, title: title, head: head, symbol: symbol, onTap: () => onOpen(r)),
            ),
          ),
        if (realRows.isEmpty) const EmptyState(icon: Icons.search_off, title: 'Nothing found'),
      ],
    );
  }
}

class _RecordChart extends StatefulWidget {
  final SheetTable table;
  final List<SheetRow> rows;
  final SheetColumn title;
  final SheetColumn head;
  final String symbol;
  const _RecordChart({
    required this.table,
    required this.rows,
    required this.title,
    required this.head,
    required this.symbol,
  });

  @override
  State<_RecordChart> createState() => _RecordChartState();
}

class _RecordChartState extends State<_RecordChart> {
  int? _sel;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final rows = widget.rows.length > 12 ? widget.rows.sublist(widget.rows.length - 12) : widget.rows;
    final vals = [
      for (final r in rows) double.tryParse(cleanNumber(r.cell(widget.head.index))?.replaceAll('%', '') ?? '') ?? 0,
    ];
    final maxY = vals.fold(0.0, (a, b) => a > b ? a : b);
    if (maxY <= 0) return const SizedBox.shrink();
    final sel = _sel ?? vals.lastIndexWhere((v) => v > 0).clamp(0, vals.length - 1);
    String label(SheetRow r) {
      final v = r.cell(widget.title.index).trim();
      return v.length <= 3 ? v : v.substring(0, 3);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
      decoration: BoxDecoration(color: c.surfaceContainerLow, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${widget.head.header} · ${rows[sel].cell(widget.title.index)}',
            style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
          ),
          CountUp(
            value: vals[sel],
            format: (v) => formatAmount(v.roundToDouble(), widget.symbol),
            style: TextStyle(color: c.onSurface, fontSize: 30, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 130,
            child: BarChart(
              BarChartData(
                maxY: maxY * 1.1,
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                barTouchData: BarTouchData(
                  handleBuiltInTouches: false,
                  touchCallback: (e, r) {
                    if (r?.spot != null && e.isInterestedForInteractions) {
                      setState(() => _sel = r!.spot!.touchedBarGroupIndex);
                    }
                  },
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: const AxisTitles(),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      getTitlesWidget: (v, _) => Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          label(rows[v.toInt()]),
                          style: TextStyle(
                            color: v.toInt() == sel ? c.primary : c.onSurfaceVariant,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < rows.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: vals[i],
                          width: rows.length > 8 ? 14 : 22,
                          borderRadius: BorderRadius.circular(6),
                          color: i == sel ? c.primary : c.primary.withValues(alpha: .25),
                        ),
                      ],
                    ),
                ],
              ),
              duration: Motion.medium,
            ),
          ),
          Text('Tap a bar to see that row', style: TextStyle(color: c.onSurfaceVariant, fontSize: 11)),
        ],
      ),
    );
  }
}

class _RecordCard extends StatelessWidget {
  final SheetTable table;
  final SheetRow row;
  final SheetColumn title;
  final SheetColumn? head;
  final String symbol;
  final VoidCallback onTap;
  const _RecordCard({
    required this.table,
    required this.row,
    required this.title,
    required this.head,
    required this.symbol,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final name = row.cell(title.index);
    final fields = [
      for (final col in table.columns)
        if (col.index != title.index && col.index != head?.index && !_Records._blank(row.cell(col.index))) col,
    ];
    final color = colorFor(name);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 4,
                    height: 34,
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                  ),
                  if (head != null && !_Records._blank(row.cell(head!.index)))
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          row.cell(head!.index),
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18, fontFeatures: tabular),
                        ),
                        Text(head!.header, style: TextStyle(color: c.onSurfaceVariant, fontSize: 11)),
                      ],
                    ),
                ],
              ),
              if (fields.isNotEmpty) ...[
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, box) {
                    final w = (box.maxWidth - 16) / 3;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final col in fields.take(12))
                          Container(
                            width: w,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: c.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  col.header,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  row.cell(col.index),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    fontFeatures: tabular,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Entry lists (spending logs and other row-per-item tabs)

class _Entries extends StatelessWidget {
  final SheetTable table;
  final List<SheetRow> rows;
  final ValueChanged<SheetRow> onOpen;
  const _Entries({required this.table, required this.rows, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final t = table;
    final hasDates = t.dateColumn != null && !t.dateColumn!.isMonthOnly;
    final symbol = t.amountColumn == null ? '' : currencyOf(t.rows.map((r) => r.cell(t.amountColumn!.index)));

    // Group by day; rows without a readable date go to the end.
    final items = <Object>[];
    if (t.amountColumn != null && hasDates) items.addAll(const [_Summary(), _Trend()]);
    if (hasDates) {
      final groups = <DateTime?, List<SheetRow>>{};
      for (final r in rows) {
        final d = t.dateOf(r);
        groups.putIfAbsent(d == null ? null : DateTime(d.year, d.month, d.day), () => []).add(r);
      }
      for (final e in groups.entries.where((e) => e.key != null)) {
        items.add(_DayHeader(e.key!, e.value.map(t.amountOf).whereType<double>().fold(0.0, (a, b) => a + b)));
        items.add(e.value);
      }
      final other = groups[null];
      if (other != null && other.isNotEmpty) {
        items.add(const _DayHeader(null, 0));
        items.add(other);
      }
    } else {
      items.add(rows);
    }
    if (rows.isEmpty) {
      return ListView(
        children: const [EmptyState(icon: Icons.search_off, title: 'Nothing found')],
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final it = items[i];
        if (it is _Summary) {
          return FadeSlideIn(
            child: _SummaryCard(table: t, symbol: symbol),
          );
        }
        if (it is _Trend) {
          return FadeSlideIn(
            index: 1,
            child: _TrendCard(table: t, symbol: symbol),
          );
        }
        if (it is _DayHeader) return _dayHeader(context, it, symbol);
        final group = it as List<SheetRow>;
        return FadeSlideIn(
          index: i,
          child: GroupCard(
            children: [for (final r in group) _EntryTile(table: t, row: r, symbol: symbol, onTap: () => onOpen(r))],
          ),
        );
      },
    );
  }

  Widget _dayHeader(BuildContext context, _DayHeader h, String symbol) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              h.day == null ? 'Other rows' : dayLabel(h.day!),
              style: TextStyle(fontWeight: FontWeight.w700, color: c.onSurfaceVariant, fontSize: 13, letterSpacing: .3),
            ),
          ),
          if (h.day != null && h.total > 0)
            Text(
              formatAmount(h.total.roundToDouble(), symbol),
              style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.w600, fontSize: 13),
            ),
        ],
      ),
    );
  }
}

class _Summary {
  const _Summary();
}

class _Trend {
  const _Trend();
}

/// Monthly spending for the last six months as a smooth area chart.
class _TrendCard extends StatelessWidget {
  final SheetTable table;
  final String symbol;
  const _TrendCard({required this.table, required this.symbol});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final months = [for (var i = 5; i >= 0; i--) DateTime(now.year, now.month - i)];
    final totals = List<double>.filled(6, 0);
    for (final r in table.rows) {
      final d = table.dateOf(r);
      final a = table.amountOf(r);
      if (d == null || a == null) continue;
      final i = months.indexWhere((m) => m.year == d.year && m.month == d.month);
      if (i >= 0) totals[i] += a;
    }
    final maxY = totals.reduce((a, b) => a > b ? a : b);
    if (maxY == 0) return const SizedBox.shrink();
    final avg = totals.where((v) => v > 0).fold(0.0, (a, b) => a + b) / totals.where((v) => v > 0).length;
    String k(double v) => v >= 100000 ? '${(v / 100000).toStringAsFixed(1)}L' : '${(v / 1000).round()}k';
    return Card(
      margin: const EdgeInsets.only(top: 10, bottom: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Last 6 months', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                Text('avg $symbol${k(avg)}/month', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 120,
              child: LineChart(
                LineChartData(
                  minY: 0,
                  maxY: maxY * 1.2,
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => c.inverseSurface,
                      getTooltipItems: (spots) => [
                        for (final s in spots)
                          LineTooltipItem(
                            '$symbol${k(s.y)}',
                            TextStyle(color: c.onInverseSurface, fontWeight: FontWeight.w700),
                          ),
                      ],
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: const AxisTitles(),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        interval: 1,
                        reservedSize: 22,
                        getTitlesWidget: (v, _) => Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            DateFormat('MMM').format(months[v.toInt()]),
                            style: TextStyle(fontSize: 11, color: c.onSurfaceVariant),
                          ),
                        ),
                      ),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: [for (var i = 0; i < 6; i++) FlSpot(i.toDouble(), totals[i])],
                      isCurved: true,
                      preventCurveOverShooting: true,
                      gradient: const LinearGradient(colors: [brand, brandAccent]),
                      barWidth: 3.5,
                      isStrokeCapRound: true,
                      dotData: FlDotData(
                        getDotPainter: (_, _, _, _) =>
                            FlDotCirclePainter(radius: 4, color: brandAccent, strokeWidth: 2, strokeColor: c.surface),
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          colors: [brand.withValues(alpha: .35), brand.withValues(alpha: 0)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                  ],
                ),
                duration: const Duration(milliseconds: 650),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayHeader {
  final DateTime? day;
  final double total;
  const _DayHeader(this.day, this.total);
}

/// Spending at a glance: today, this month vs last month, and where this
/// month's money went (or last month's, early in a new month).
class _SummaryCard extends StatelessWidget {
  final SheetTable table;
  final String symbol;
  const _SummaryCard({required this.table, required this.symbol});

  @override
  Widget build(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface;
    final now = DateTime.now();
    final last = DateTime(now.year, now.month - 1);
    final tag = table.tagColumn;
    var today = 0.0, month = 0.0, prev = 0.0;
    final byTag = <String, double>{}, byTagPrev = <String, double>{};
    for (final r in table.rows) {
      final d = table.dateOf(r);
      final a = table.amountOf(r);
      if (d == null || a == null) continue;
      final t = tag == null ? '' : r.cell(tag.index);
      if (d.year == now.year && d.month == now.month) {
        month += a;
        if (d.day == now.day) today += a;
        if (t.isNotEmpty) byTag[t] = (byTag[t] ?? 0) + a;
      } else if (d.year == last.year && d.month == last.month) {
        prev += a;
        if (t.isNotEmpty) byTagPrev[t] = (byTagPrev[t] ?? 0) + a;
      }
    }
    final useLast = month == 0 && prev > 0;
    final split = useLast ? byTagPrev : byTag;
    final splitTotal = split.values.fold(0.0, (a, b) => a + b);
    final top = (split.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(4).toList();

    Widget stat(String label, double v) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: fg.withValues(alpha: .75), fontSize: 12)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatAmount(v.roundToDouble(), symbol),
              maxLines: 1,
              style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 20),
            ),
          ),
        ],
      ),
    );

    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [brand, brandAccent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [BoxShadow(color: brand.withValues(alpha: .3), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              stat('Today', today),
              stat(DateFormat('MMMM').format(now), month),
              stat(DateFormat('MMMM').format(last), prev),
            ],
          ),
          if (top.isNotEmpty && splitTotal > 0) ...[
            const SizedBox(height: 14),
            Text(
              '${useLast ? DateFormat('MMMM').format(last) : 'This month'} by ${tag!.header.toLowerCase()}',
              style: TextStyle(color: fg.withValues(alpha: .75), fontSize: 12),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 8,
                child: Row(
                  children: [
                    for (final e in top)
                      Expanded(
                        flex: (e.value / splitTotal * 1000).round().clamp(1, 1000),
                        child: Container(color: colorFor(e.key)),
                      ),
                    if (top.fold(0.0, (s, e) => s + e.value) < splitTotal)
                      Expanded(
                        flex: ((splitTotal - top.fold(0.0, (s, e) => s + e.value)) / splitTotal * 1000).round().clamp(
                          1,
                          1000,
                        ),
                        child: Container(color: fg.withValues(alpha: .2)),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                for (final e in top)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: colorFor(e.key), shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${e.key} ${(e.value / splitTotal * 100).round()}%',
                        style: TextStyle(color: fg, fontSize: 12),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  final SheetTable table;
  final SheetRow row;
  final String symbol;
  final VoidCallback onTap;
  const _EntryTile({required this.table, required this.row, required this.symbol, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = table;
    final tag = t.tagColumn;
    final tagText = tag == null ? '' : row.cell(tag.index);
    final title = t.titleColumn == null ? '' : row.cell(t.titleColumn!.index);
    final hidden = {t.titleColumn?.index, t.amountColumn?.index, t.dateColumn?.index, tag?.index};
    // Other short, useful details: choice columns that aren't pre-filled or formulas.
    final details = [
      if (tagText.isNotEmpty) tagText,
      for (final col in t.columns)
        if (!hidden.contains(col.index) &&
            !col.formula &&
            !col.prefilled &&
            !col.isMonthOnly &&
            row.cell(col.index).isNotEmpty)
          if (col.choices.isNotEmpty || row.cell(col.index).length <= 24) row.cell(col.index),
    ].take(3).join(' · ');
    final amount = t.amountOf(row);
    final color = c.onSurfaceVariant;
    return Card(
      margin: EdgeInsets.zero,
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.surfaceContainerHigh, shape: BoxShape.circle),
                child: categoryIcon(tagText) != null
                    ? Icon(categoryIcon(tagText), color: color, size: 20)
                    : Text(
                        (tagText.isNotEmpty ? tagText : title).characters.firstOrNull?.toUpperCase() ?? '•',
                        style: TextStyle(color: color, fontWeight: FontWeight.w700),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isEmpty ? '(no description)' : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (details.isNotEmpty)
                      Text(
                        details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                      ),
                  ],
                ),
              ),
              if (amount != null) ...[
                const SizedBox(width: 8),
                Text(formatAmount(amount, symbol), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Daily grids (one row per day, one column per hour)

class _GridDays extends StatelessWidget {
  final SheetTable table;
  final List<SheetRow> rows;
  final ValueChanged<SheetRow> onOpen;
  const _GridDays({required this.table, required this.rows, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final t = table;
    final today = DateUtils.dateOnly(DateTime.now());
    // Future days are noise in a log: hide them.
    final shown = rows.where((r) {
      final d = t.dateOf(r);
      return d == null || !d.isAfter(today);
    }).toList();
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
      itemCount: shown.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) return _Legend(table: t);
        return FadeSlideIn(
          index: i,
          child: Pressable(
            child: _DayCard(table: t, row: shown[i - 1], onTap: () => onOpen(shown[i - 1])),
          ),
        );
      },
    );
  }
}

class _Legend extends StatelessWidget {
  final SheetTable table;
  const _Legend({required this.table});

  @override
  Widget build(BuildContext context) {
    final codes = table.gridCodes;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        children: [
          for (final code in codes)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: colorFor(code), shape: BoxShape.circle),
                ),
                const SizedBox(width: 4),
                Text(table.codeLabel(code), style: const TextStyle(fontSize: 12)),
              ],
            ),
        ],
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  final SheetTable table;
  final SheetRow row;
  final VoidCallback onTap;
  const _DayCard({required this.table, required this.row, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final cols = table.gridColumns;
    final d = table.dateOf(row);
    final values = [for (final col in cols) row.cell(col.index)];
    final counts = <String, int>{};
    for (final v in values.where((v) => v.isNotEmpty)) {
      counts[v] = (counts[v] ?? 0) + 1;
    }
    final top = (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(3);
    final empty = counts.isEmpty;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      d == null ? row.cell(0) : dayLabel(d),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (empty)
                    Text(
                      'Tap to log',
                      style: TextStyle(color: c.primary, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 14,
                  child: Row(
                    children: [
                      for (final v in values)
                        Expanded(
                          child: Container(
                            margin: const EdgeInsets.only(right: 1),
                            color: v.isEmpty ? c.surfaceContainerHighest : colorFor(v),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (!empty) ...[
                const SizedBox(height: 8),
                Text(
                  top.map((e) => '${table.codeLabel(e.key)} ${e.value}h').join(' · '),
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
