import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../sheets/sheet_table.dart';
import '../../sheets/sheets_api.dart';
import '../../sheets/sheets_store.dart';
import '../widgets/common.dart';
import '../widgets/sheet_style.dart';
import '../widgets/tab_picker.dart';

/// One spreadsheet: tab switcher on top, that tab's entries below.
class SheetViewScreen extends ConsumerStatefulWidget {
  final String id;
  const SheetViewScreen({super.key, required this.id});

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
                decoration: const InputDecoration(
                  hintText: 'Search',
                  filled: false,
                  border: InputBorder.none,
                ),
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
              const PopupMenuItem(value: 'refresh', child: ListTile(leading: Icon(Icons.refresh), title: Text('Refresh'))),
            ],
          ),
        ],
      ),
      floatingActionButton: _tab != null && canWrite && table != null
          ? FloatingActionButton.extended(
              heroTag: null,
              onPressed: () => context.push(_rowPath(table.isGrid ? _todayRow(table) : null)),
              icon: Icon(table.isGrid ? Icons.edit_calendar : Icons.add),
              label: Text(table.isGrid ? 'Log today' : 'Add'),
            )
          : null,
      body: info.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(icon: Icons.lock_outline, title: 'Could not open this sheet', message: '$e'),
        data: (info) {
          final saved = ref.watch(connectedSheetsProvider).value?.where((s) => s.id == widget.id).firstOrNull;
          final visible = saved?.visibleTabs(info.tabs) ?? info.tabs;
          final tab = visible.where((t) => t.gid == _tab?.gid).firstOrNull ?? visible.firstOrNull;
          if (tab?.gid != _tab?.gid) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _tab = tab);
            });
          }
          return Column(children: [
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
                child: Row(children: [
                  Icon(Icons.visibility_outlined, size: 18, color: c.onSecondaryContainer),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('View only. Sign in on the Sheets tab to add and edit.', style: TextStyle(fontSize: 13))),
                ]),
              ),
            if (tab != null) Expanded(child: _tabBody(tab)),
          ]);
        },
      ),
    );
  }

  /// Today's row in a daily grid, else the next free row.
  int? _todayRow(SheetTable t) {
    final now = DateTime.now();
    return t.rows.where((r) {
      final d = t.dateOf(r);
      return d != null && d.year == now.year && d.month == now.month && d.day == now.day;
    }).firstOrNull?.number;
  }

  Widget _tabBody(TabInfo tab) {
    final table = ref.watch(sheetTableProvider(_key(tab)));
    return table.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(icon: Icons.error_outline, title: 'Could not load ${tab.title}', message: '$e'),
      data: (t) {
        if (t.columns.isEmpty) return const EmptyState(icon: Icons.table_rows_outlined, title: 'This tab looks empty.');
        final q = _query.toLowerCase();
        var rows = t.rows.where((r) => q.isEmpty || r.cells.any((c) => c.toLowerCase().contains(q))).toList();
        if (_newestFirst) rows = rows.reversed.toList();
        return RefreshIndicator(
          onRefresh: () => ref.refresh(sheetTableProvider(_key(tab)).future),
          child: t.isGrid
              ? _GridDays(table: t, rows: rows, onOpen: (r) => context.push(_rowPath(r.number)))
              : _Entries(table: t, rows: rows, onOpen: (r) => context.push(_rowPath(r.number))),
        );
      },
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
    if (t.amountColumn != null && hasDates) items.add(const _Summary());
    if (hasDates) {
      final groups = <DateTime?, List<SheetRow>>{};
      for (final r in rows) {
        final d = t.dateOf(r);
        groups.putIfAbsent(d == null ? null : DateTime(d.year, d.month, d.day), () => []).add(r);
      }
      for (final e in groups.entries.where((e) => e.key != null)) {
        items.add(_DayHeader(e.key!, e.value.map(t.amountOf).whereType<double>().fold(0.0, (a, b) => a + b)));
        items.addAll(e.value);
      }
      final other = groups[null];
      if (other != null && other.isNotEmpty) {
        items.add(const _DayHeader(null, 0));
        items.addAll(other);
      }
    } else {
      items.addAll(rows);
    }
    if (rows.isEmpty) {
      return ListView(children: const [EmptyState(icon: Icons.search_off, title: 'Nothing found')]);
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final it = items[i];
        if (it is _Summary) return _SummaryCard(table: t, symbol: symbol);
        if (it is _DayHeader) return _dayHeader(context, it, symbol);
        return _EntryTile(table: t, row: it as SheetRow, symbol: symbol, onTap: () => onOpen(it));
      },
    );
  }

  Widget _dayHeader(BuildContext context, _DayHeader h, String symbol) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
      child: Row(children: [
        Expanded(
          child: Text(h.day == null ? 'Other rows' : dayLabel(h.day!),
              style: TextStyle(fontWeight: FontWeight.w700, color: c.onSurfaceVariant, fontSize: 13, letterSpacing: .3)),
        ),
        if (h.day != null && h.total > 0)
          Text(formatAmount(h.total, symbol), style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.w600, fontSize: 13)),
      ]),
    );
  }
}

class _Summary {
  const _Summary();
}

class _DayHeader {
  final DateTime? day;
  final double total;
  const _DayHeader(this.day, this.total);
}

class _SummaryCard extends StatelessWidget {
  final SheetTable table;
  final String symbol;
  const _SummaryCard({required this.table, required this.symbol});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final now = DateTime.now();
    var today = 0.0, month = 0.0, count = 0;
    for (final r in table.rows) {
      final d = table.dateOf(r);
      final a = table.amountOf(r);
      if (d == null || a == null) continue;
      if (d.year == now.year && d.month == now.month) {
        month += a;
        count++;
        if (d.day == now.day) today += a;
      }
    }
    Widget stat(String label, String value) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: c.onPrimaryContainer.withValues(alpha: .75), fontSize: 12)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, maxLines: 1, style: TextStyle(color: c.onPrimaryContainer, fontWeight: FontWeight.w800, fontSize: 20)),
            ),
          ]),
        );
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(20)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        stat('Today', formatAmount(today.roundToDouble(), symbol)),
        stat('This month', formatAmount(month.roundToDouble(), symbol)),
        stat('Entries', '$count'),
      ]),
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
        if (!hidden.contains(col.index) && !col.formula && !col.prefilled && !col.isMonthOnly && row.cell(col.index).isNotEmpty)
          if (col.choices.isNotEmpty || row.cell(col.index).length <= 24) row.cell(col.index),
    ].take(3).join(' · ');
    final amount = t.amountOf(row);
    final color = colorFor(tagText.isEmpty ? title : tagText);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
          child: Row(children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: color.withValues(alpha: .18),
              child: Text(
                (tagText.isNotEmpty ? tagText : title).characters.firstOrNull?.toUpperCase() ?? '•',
                style: TextStyle(color: color, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title.isEmpty ? '(no description)' : title,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                if (details.isNotEmpty)
                  Text(details, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
              ]),
            ),
            if (amount != null) ...[
              const SizedBox(width: 8),
              Text(formatAmount(amount, symbol), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ],
          ]),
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
        return _DayCard(table: t, row: shown[i - 1], onTap: () => onOpen(shown[i - 1]));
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
      child: Wrap(spacing: 10, runSpacing: 6, children: [
        for (final code in codes)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: colorFor(code), shape: BoxShape.circle)),
            const SizedBox(width: 4),
            Text(table.codeLabel(code), style: const TextStyle(fontSize: 12)),
          ]),
      ]),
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
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(d == null ? row.cell(0) : dayLabel(d), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (empty) Text('Tap to log', style: TextStyle(color: c.primary, fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 14,
                child: Row(children: [
                  for (final v in values)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.only(right: 1),
                        color: v.isEmpty ? c.surfaceContainerHighest : colorFor(v),
                      ),
                    ),
                ]),
              ),
            ),
            if (!empty) ...[
              const SizedBox(height: 8),
              Text(
                top.map((e) => '${table.codeLabel(e.key)} ${e.value}h').join(' · '),
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
