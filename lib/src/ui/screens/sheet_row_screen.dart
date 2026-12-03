import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../notifications/reminder_prefs.dart';
import '../../sheets/sheet_table.dart';
import '../../sheets/sheets_api.dart';
import '../../sheets/sheets_store.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/sheet_style.dart';

/// Add a row or edit one. Built from the tab's header row, so it works for
/// any sheet; hourly-log tabs get a tap-to-paint grid instead of a form.
class SheetRowScreen extends ConsumerWidget {
  final String id;
  final String tab;
  final int gid;
  final int? row;
  const SheetRowScreen({super.key, required this.id, required this.tab, required this.gid, this.row});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final table = ref.watch(sheetTableProvider((id: id, tab: tab, gid: gid)));
    return table.when(
      loading: () => const Scaffold(body: SkeletonList(rows: 5, header: false)),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: Center(
          child: ErrorState(
            title: 'Could not open this entry',
            error: e,
            onRetry: () => ref.invalidate(sheetSourceProvider),
          ),
        ),
      ),
      data: (t) => _RowEditor(
        key: ValueKey('$tab-$row'),
        table: t,
        tab: TabInfo(tab, gid),
        sheetId: id,
        existing: row == null ? null : t.rows.where((r) => r.number == row).firstOrNull,
      ),
    );
  }
}

/// Digits, one decimal point and a leading minus.
final _numberOnly = FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d*'));

class _RowEditor extends ConsumerStatefulWidget {
  final SheetTable table;
  final TabInfo tab;
  final String sheetId;
  final SheetRow? existing;
  const _RowEditor({super.key, required this.table, required this.tab, required this.sheetId, this.existing});

  @override
  ConsumerState<_RowEditor> createState() => _RowEditorState();
}

class _RowEditorState extends ConsumerState<_RowEditor> {
  final _ctl = <int, TextEditingController>{};
  final _original = <int, String>{};
  bool _saving = false;
  String? _paint; // grid editor: the code being painted

  SheetTable get t => widget.table;
  bool get isNew => widget.existing == null;

  @override
  void initState() {
    super.initState();
    for (final col in t.columns) {
      var v = widget.existing?.cell(col.index) ?? (col.index < t.nextRowCells.length ? t.nextRowCells[col.index] : '');
      if (isNew && v.isEmpty && col.kind == ColumnKind.date && col.writable) v = _fmt(col, DateTime.now());
      if (col.kind == ColumnKind.number && col.writable) v = cleanNumber(v) ?? v;
      _original[col.index] = v;
      _ctl[col.index] = TextEditingController(text: v);
    }
    if (t.isGrid) _paint = t.gridCodes.firstOrNull;
  }

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _fmt(SheetColumn col, DateTime d) {
    final s = DateFormat(col.datePattern ?? 'd MMMM yyyy', 'en_US').format(d);
    return col.isMonthOnly ? ' $s' : s; // matches " November 2026" style
  }

  DateTime? _parse(SheetColumn col, String v) {
    try {
      final d = DateFormat(col.datePattern ?? 'd MMMM yyyy', 'en_US').parseStrict(v.trim());
      return (col.datePattern ?? '').contains('y') ? d : DateTime(DateTime.now().year, d.month, d.day);
    } catch (_) {
      return null;
    }
  }

  /// Setting the date also keeps a month-only column in step.
  void _setDate(SheetColumn col, DateTime d) {
    setState(() {
      _ctl[col.index]!.text = _fmt(col, d);
      final m = t.monthColumn;
      if (m != null && m.writable && m.index != col.index) _ctl[m.index]!.text = _fmt(m, d);
    });
  }

  @override
  Widget build(BuildContext context) {
    final canWrite = ref.watch(sheetSourceProvider).canWrite;
    final dateCol = t.dateColumn;
    final date = dateCol == null ? null : _parse(dateCol, _ctl[dateCol.index]!.text);
    final title = t.isGrid && date != null
        ? dayLabel(date)
        : isNew
        ? 'New entry'
        : 'Edit entry';
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (!isNew && canWrite && !t.isGrid)
            IconButton(
              tooltip: 'Delete entry',
              icon: const Icon(Icons.delete_outline),
              onPressed: _saving ? null : _delete,
            ),
        ],
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            Text(
              widget.tab.title,
              style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
      // Save lives in the body so it stays visible just above the keyboard.
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Column(
          children: [
            Expanded(child: t.isGrid ? _gridBody(canWrite) : _formBody(canWrite)),
            if (canWrite)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Text(isNew ? 'Save' : 'Save changes'),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------- form layout

  Widget _formBody(bool canWrite) {
    final amount = t.amountColumn;
    final titleCol = t.titleColumn?.kind == ColumnKind.text ? t.titleColumn : null;
    final dateCol = t.dateColumn?.isMonthOnly == false ? t.dateColumn : null;
    final choiceCols = t.columns
        .where((c) => c.writable && c.choices.isNotEmpty && !c.prefilled && c.kind != ColumnKind.date)
        .toList();
    final shown = {amount?.index, titleCol?.index, dateCol?.index, ...choiceCols.map((c) => c.index)};
    final others = t.columns
        .where((c) => !shown.contains(c.index) && c.writable && !c.prefilled && !c.isMonthOnly)
        .toList();
    final extra = t.columns
        .where((c) => !shown.contains(c.index) && (c.formula || c.prefilled || c.isMonthOnly))
        .toList();
    final symbol = amount == null ? '' : currencyOf(t.rows.map((r) => r.cell(amount.index)));

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (amount != null) ...[
          _label(amount.header),
          TextField(
            controller: _ctl[amount.index],
            enabled: canWrite,
            autofocus: isNew && canWrite,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_numberOnly],
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
              prefixIcon: symbol.isEmpty
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(left: 18, right: 8),
                      child: Text(symbol, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700)),
                    ),
              prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
              hintText: '0',
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (titleCol != null) ...[
          _label(titleCol.header),
          TextField(
            controller: _ctl[titleCol.index],
            enabled: canWrite,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(hintText: 'What was it?'),
          ),
          const SizedBox(height: 18),
        ],
        for (final col in choiceCols) ...[_label(col.header), _choices(col, canWrite), const SizedBox(height: 18)],
        if (dateCol != null) ...[_label(dateCol.header), _dateChips(dateCol, canWrite), const SizedBox(height: 18)],
        for (final col in others) ...[_label(col.header), _plainField(col, canWrite), const SizedBox(height: 18)],
        if (extra.isNotEmpty)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('More fields', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              subtitle: Text(
                extra.map((c) => c.header).join(', '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
              children: [
                for (final col in extra)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: col.formula
                        ? InputDecorator(
                            decoration: InputDecoration(
                              labelText: col.header,
                              helperText: 'Calculated by the sheet',
                              enabled: false,
                            ),
                            child: Text(_ctl[col.index]!.text.isEmpty ? '—' : _ctl[col.index]!.text),
                          )
                        : TextField(
                            controller: _ctl[col.index],
                            enabled: canWrite,
                            decoration: InputDecoration(
                              labelText: col.header,
                              helperText: col.isMonthOnly
                                  ? 'Follows the date automatically'
                                  : 'Usually the same on every row',
                            ),
                          ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      text,
      style: TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 13,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _choices(SheetColumn col, bool canWrite) {
    final ctl = _ctl[col.index]!;
    final current = ctl.text;
    final options = [...col.choices];
    if (current.isNotEmpty && !options.contains(current)) options.insert(0, current);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          ChoiceChip(
            label: Text(o),
            showCheckmark: false,
            selected: current == o,
            avatar: CircleAvatar(backgroundColor: colorFor(o), radius: 5),
            onSelected: canWrite ? (_) => setState(() => ctl.text = current == o ? '' : o) : null,
          ),
        if (canWrite)
          ActionChip(
            avatar: const Icon(Icons.add, size: 18),
            label: const Text('New'),
            onPressed: () async {
              final v = await _ask(col.header, current);
              if (v != null) setState(() => ctl.text = v);
            },
          ),
      ],
    );
  }

  Widget _dateChips(SheetColumn col, bool canWrite) {
    final ctl = _ctl[col.index]!;
    final now = DateUtils.dateOnly(DateTime.now());
    final picked = _parse(col, ctl.text);
    bool same(DateTime? a, DateTime b) => a != null && a.year == b.year && a.month == b.month && a.day == b.day;
    final yesterday = now.subtract(const Duration(days: 1));
    final isOther = picked != null && !same(picked, now) && !same(picked, yesterday);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          label: const Text('Today'),
          showCheckmark: false,
          selected: same(picked, now),
          onSelected: canWrite ? (_) => _setDate(col, now) : null,
        ),
        ChoiceChip(
          label: const Text('Yesterday'),
          showCheckmark: false,
          selected: same(picked, yesterday),
          onSelected: canWrite ? (_) => _setDate(col, yesterday) : null,
        ),
        ChoiceChip(
          avatar: const Icon(Icons.calendar_today_outlined, size: 16),
          label: Text(
            isOther
                ? DateFormat('d MMM yyyy').format(picked)
                : (picked == null && ctl.text.isNotEmpty ? ctl.text : 'Pick date'),
          ),
          showCheckmark: false,
          selected: isOther,
          onSelected: canWrite
              ? (_) async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: picked ?? now,
                    firstDate: DateTime(now.year - 20),
                    lastDate: DateTime(now.year + 20),
                  );
                  if (d != null) _setDate(col, d);
                }
              : null,
        ),
      ],
    );
  }

  Widget _plainField(SheetColumn col, bool canWrite) {
    if (col.kind == ColumnKind.date) return _dateChips(col, canWrite);
    return TextField(
      controller: _ctl[col.index],
      enabled: canWrite,
      inputFormatters: col.kind == ColumnKind.number ? [_numberOnly] : null,
      keyboardType: col.kind == ColumnKind.number
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : TextInputType.text,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(),
    );
  }

  Future<String?> _ask(String label, String initial) {
    final ctl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(label),
        content: TextField(controller: ctl, autofocus: true, textCapitalization: TextCapitalization.words),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('Use')),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- grid layout

  Widget _gridBody(bool canWrite) {
    final c = Theme.of(context).colorScheme;
    final cols = t.gridColumns;
    final codes = t.gridCodes;
    final hours = cols.every((col) => shortHour(col.header) != col.header);
    final gridIdx = cols.map((c) => c.index).toSet();
    final others = t.columns
        .where((col) => !gridIdx.contains(col.index) && col.writable && col.kind != ColumnKind.date && !col.prefilled)
        .toList();
    final counts = <String, int>{};
    for (final col in cols) {
      final v = _ctl[col.index]!.text;
      if (v.isNotEmpty) counts[v] = (counts[v] ?? 0) + 1;
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (canWrite) ...[
          Text(
            'Pick an activity, then tap the ${hours ? 'hours' : 'cells'} to fill. Tap again to clear.',
            style: TextStyle(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final code in codes)
                ChoiceChip(
                  showCheckmark: false,
                  selected: _paint == code,
                  avatar: CircleAvatar(backgroundColor: colorFor(code), radius: 6),
                  label: Text(t.codeLabel(code)),
                  onSelected: (_) => setState(() => _paint = code),
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.25,
          children: [for (final col in cols) _hourCell(col, canWrite)],
        ),
        if (counts.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
                Chip(
                  avatar: CircleAvatar(backgroundColor: colorFor(e.key), radius: 6),
                  label: Text('${t.codeLabel(e.key)} · ${e.value}${hours ? 'h' : ''}'),
                ),
            ],
          ),
        ],
        for (final col in others) ...[const SizedBox(height: 18), _label(col.header), _plainField(col, canWrite)],
      ],
    );
  }

  Widget _hourCell(SheetColumn col, bool canWrite) {
    final c = Theme.of(context).colorScheme;
    final ctl = _ctl[col.index]!;
    final v = ctl.text;
    final color = v.isEmpty ? null : colorFor(v);
    return Material(
      color: color?.withValues(alpha: .22) ?? c.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: !canWrite || _paint == null ? null : () => setState(() => ctl.text = v == _paint ? '' : _paint!),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: color == null ? null : Border.all(color: color, width: 1.5),
          ),
          padding: const EdgeInsets.all(6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(shortHour(col.header), style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
              const SizedBox(height: 2),
              Text(
                v.isEmpty ? '–' : t.codeLabel(v),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: color ?? c.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------- save

  /// Writes [cells] and puts every formula column of the row back. Google
  /// Sheets can drop a row's formulas when the row is filled in through the
  /// API, so they are re-written in the same update, as a fill-down would.
  Future<void> _write(int row, Map<int, String> cells) async {
    final all = {...cells};
    for (final col in t.columns.where((c) => c.formula)) {
      final f = t.formulaFor(col, row);
      if (f != null) all[col.index] = f;
    }
    await ref.read(sheetSourceProvider).writeCells(widget.sheetId, widget.tab, row, all);
    if (cells.values.any((v) => v.trim().isNotEmpty)) await ref.read(lastLoggedProvider.notifier).markToday();
    ref.invalidate(sheetTableProvider((id: widget.sheetId, tab: widget.tab.title, gid: widget.tab.gid)));
  }

  /// Empties the row's own cells; pre-filled cells (like the month) and
  /// formulas stay, so the row is ready to be used again.
  Future<void> _delete() async {
    final row = widget.existing;
    if (row == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this entry?'),
        content: Text('Clears row ${row.number} in ${widget.tab.title}. Formulas and pre-filled cells stay.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final cells = {
      for (final col in t.writableColumns)
        if (!col.prefilled && row.cell(col.index).isNotEmpty) col.index: '',
    };
    setState(() => _saving = true);
    try {
      await _write(row.number, cells);
      messenger.showSnackBar(SnackBar(content: Text('Entry deleted from ${widget.tab.title}')));
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  Future<void> _save() async {
    final cells = <int, String>{};
    for (final col in t.writableColumns) {
      final v = _ctl[col.index]!.text;
      // New rows: write what was filled in, but don't rewrite cells the
      // prepared row already had unchanged.
      final prefilled = col.index < t.nextRowCells.length && t.nextRowCells[col.index] == v;
      if (isNew ? v.trim().isNotEmpty && !prefilled : v != _original[col.index]) cells[col.index] = v;
    }
    final messenger = ScaffoldMessenger.of(context);
    if (cells.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(isNew ? 'Fill in at least one field.' : 'Nothing changed.')));
      return;
    }
    final amount = t.amountColumn;
    if (isNew && amount != null && (_ctl[amount.index]!.text.trim().isEmpty)) {
      messenger.showSnackBar(SnackBar(content: Text('Enter the ${amount.header.toLowerCase()}.')));
      return;
    }
    setState(() => _saving = true);
    try {
      final row =
          widget.existing?.number ??
          (await freshTable(ref, (id: widget.sheetId, tab: widget.tab.title, gid: widget.tab.gid))).nextRow;
      await _write(row, cells);
      messenger.showSnackBar(SnackBar(content: Text('Saved to ${widget.tab.title}')));
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }
}
