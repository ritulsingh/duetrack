import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../../gym/gym_game.dart';
import '../../gym/gym_plan.dart';
import '../../gym/gym_progress.dart';
import '../../notifications/notification_service.dart';
import '../../notifications/reminder_prefs.dart';
import '../widgets/common.dart';
import '../widgets/tip.dart';

final _dayFmt = DateFormat('d MMM');
String _tonnes(double kg) => kg >= 1000 ? '${(kg / 1000).toStringAsFixed(kg >= 10000 ? 0 : 1)} t' : '${kg.round()} kg';
String _signed(double v, String unit) =>
    '${v > 0
        ? '+'
        : v < 0
        ? '−'
        : ''}${num1(v.abs())} $unit';

/// A line over time, with the date under it and the value on touch.
class TrendChart extends StatelessWidget {
  final List<(DateTime, double)> points;
  final String unit;
  final double height;
  const TrendChart({super.key, required this.points, required this.unit, this.height = 200});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    if (points.length < 2) {
      return SizedBox(
        height: 80,
        child: Center(
          child: Text('Log this a second time to see the trend.', style: TextStyle(color: c.onSurfaceVariant)),
        ),
      );
    }
    final first = points.first.$1;
    double x(DateTime d) => d.difference(first).inHours / 24;
    final ys = points.map((p) => p.$2);
    final lo = ys.reduce(math.min);
    final hi = ys.reduce(math.max);
    final pad = math.max((hi - lo) * .15, 1.0);
    final span = x(points.last.$1);
    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minY: (lo - pad).floorToDouble(),
          maxY: (hi + pad).ceilToDouble(),
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(color: c.outlineVariant, strokeWidth: 1, dashArray: [4, 4]),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                getTitlesWidget: (v, meta) => v == meta.min || v == meta.max
                    ? const SizedBox.shrink()
                    : Text(num1(v), style: TextStyle(fontSize: 10, color: c.onSurfaceVariant)),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                interval: math.max(1, span / 3),
                getTitlesWidget: (v, meta) => v == meta.max && v != span
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _dayFmt.format(first.add(Duration(hours: (v * 24).round()))),
                          style: TextStyle(fontSize: 10, color: c.onSurfaceVariant),
                        ),
                      ),
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => c.inverseSurface,
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(
                    '${num1(s.y)} $unit\n${_dayFmt.format(points[s.spotIndex].$1)}',
                    TextStyle(color: c.onInverseSurface, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (final p in points) FlSpot(x(p.$1), p.$2)],
              isCurved: true,
              curveSmoothness: .2,
              preventCurveOverShooting: true,
              color: c.primary,
              barWidth: 3,
              isStrokeCapRound: true,
              dotData: FlDotData(
                getDotPainter: (_, _, _, _) =>
                    FlDotCirclePainter(radius: 4, color: c.primary, strokeWidth: 2, strokeColor: c.surface),
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  colors: [c.primary.withValues(alpha: .3), c.primary.withValues(alpha: 0)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  final String value;
  final String label;
  final Color? color;
  const _Figure(this.value, this.label, {this.color});

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    ),
  );
}

Color _changeColor(BuildContext context, double v, {bool lowerIsBetter = false}) {
  final c = Theme.of(context).colorScheme;
  if (v == 0) return c.onSurfaceVariant;
  return (v > 0) != lowerIsBetter ? Colors.green.shade700 : c.error;
}

// ---------------------------------------------------------------- Gym screen parts

/// Shortcuts on the Gym screen: body, weekly summary, and every lift.
class GymProgressSection extends StatelessWidget {
  final Ledger ledger;
  const GymProgressSection({super.key, required this.ledger});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final weights = ledger.bodyWith('weight');
    final lastWeek = ledger.weekSummary(weekStart(DateTime.now()).subtract(const Duration(days: 7)));
    final thisWeek = ledger.weekSummary(weekStart(DateTime.now()));
    final showLast = thisWeek.days == 0 && lastWeek.days > 0;
    final week = showLast ? lastWeek : thisWeek;
    final lifts = ledger.lifts();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Progress'),
        Row(
          children: [
            Expanded(
              child: _Tile(
                icon: Icons.monitor_weight_outlined,
                title: 'Body',
                value: weights.isEmpty ? 'Add weight' : '${num1(weights.last.weight!)} kg',
                sub: weights.length < 2
                    ? 'Weight & measurements'
                    : '${_signed(weights.last.weight! - weights.first.weight!, 'kg')} since ${_dayFmt.format(weights.first.date)}',
                onTap: () => context.push('/gym/body'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Tile(
                icon: Icons.insights_rounded,
                title: showLast ? 'Last week' : 'This week',
                value: week.days == 1 ? '1 workout' : '${week.days} workouts',
                sub: '${_tonnes(week.volume)} moved · +${week.xp} XP',
                onTap: () => context.push('/gym/week?start=${DateFormat('yyyy-MM-dd').format(week.start)}'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          child: lifts.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.show_chart_rounded, color: c.primary),
                      const SizedBox(width: 12),
                      const Expanded(child: Text('Log a few workouts and a chart for each lift shows up here.')),
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (final l in lifts)
                      ListTile(
                        title: Text(l.exercise, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          'Best ${kgLabel(l.bestKg)} · ${l.sessions.length} '
                          'session${l.sessions.length == 1 ? '' : 's'}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (l.sessions.length > 1)
                              Text(
                                _signed(l.gainKg, 'kg'),
                                style: TextStyle(fontWeight: FontWeight.w700, color: _changeColor(context, l.gainKg)),
                              ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                        onTap: () => openLift(context, l.exercise),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

void openLift(BuildContext context, String exercise) =>
    context.push(Uri(path: '/gym/lift', queryParameters: {'name': exercise}).toString());

class _Tile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final String sub;
  final VoidCallback onTap;
  const _Tile({required this.icon, required this.title, required this.value, required this.sub, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: c.primary),
                  const SizedBox(width: 6),
                  Text(title, style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
                ],
              ),
              const SizedBox(height: 6),
              Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(
                sub,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: c.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- One lift

/// One exercise over time: heaviest set, estimated max, and every session.
class LiftScreen extends StatefulWidget {
  final String exercise;
  const LiftScreen({super.key, required this.exercise});

  @override
  State<LiftScreen> createState() => _LiftScreenState();
}

class _LiftScreenState extends State<LiftScreen> {
  var _show = 'top';

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.exercise)),
      body: LedgerView(
        builder: (context, ledger) {
          final sessions = ledger.sessionsOf(widget.exercise);
          if (sessions.isEmpty) {
            return const EmptyState(icon: Icons.show_chart_rounded, title: 'Not logged yet');
          }
          final points = [
            for (final s in sessions)
              (
                s.date,
                switch (_show) {
                  'max' => s.bestMax,
                  'volume' => s.volume,
                  _ => s.topKg,
                },
              ),
          ];
          final best = sessions.map((s) => s.topKg).reduce(math.max);
          final gain = sessions.last.topKg - sessions.first.topKg;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          _Figure(kgLabel(best), 'best'),
                          _Figure(
                            sessions.length > 1 ? _signed(gain, 'kg') : '–',
                            'since ${_dayFmt.format(sessions.first.date)}',
                            color: _changeColor(context, gain),
                          ),
                          _Figure('${sessions.length}', 'sessions'),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 'top', label: Text('Heaviest')),
                          ButtonSegment(value: 'max', label: Text('Est. max')),
                          ButtonSegment(value: 'volume', label: Text('Volume')),
                        ],
                        selected: {_show},
                        onSelectionChanged: (s) => setState(() => _show = s.first),
                      ),
                      const SizedBox(height: 16),
                      TrendChart(points: points, unit: 'kg'),
                      const SizedBox(height: 8),
                      Text(switch (_show) {
                        'max' => 'What you could probably lift for 1 rep, worked out from your best set.',
                        'volume' => 'Weight × reps for every set, added up.',
                        _ => 'The heaviest set you did each session.',
                      }, style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
                    ],
                  ),
                ),
              ),
              const SectionHeader('Sessions'),
              for (final s in sessions.reversed)
                Card(
                  child: ListTile(
                    title: Text(
                      DateFormat('EEE, d MMM').format(s.date),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(s.sets.map(setLabel).join(' · ')),
                    trailing: s.topKg == best ? Icon(Icons.emoji_events_rounded, color: c.primary) : null,
                    onTap: () => context.push('/gym/workout/${s.workoutId}'),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- Body

/// Weight and tape measurements over time.
class BodyScreen extends ConsumerStatefulWidget {
  const BodyScreen({super.key});

  @override
  ConsumerState<BodyScreen> createState() => _BodyScreenState();
}

class _BodyScreenState extends ConsumerState<BodyScreen> {
  var _metric = 'weight';

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return LedgerView(
      builder: (context, ledger) {
        final entries = ledger.bodyByDate;
        final series = ledger.bodyWith(_metric);
        final unit = bodyUnit(_metric);
        final latest = series.lastOrNull?.value(_metric);
        final change = series.length > 1 ? latest! - series.first.value(_metric)! : null;
        final month = series.where((b) => b.date.isAfter(DateTime.now().subtract(const Duration(days: 30)))).toList();
        final monthChange = month.length > 1 ? month.last.value(_metric)! - month.first.value(_metric)! : null;
        return Scaffold(
          appBar: AppBar(title: const Text('Body')),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: null,
            onPressed: () => _edit(context, ledger),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Check in'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (id, label, _) in bodyMetrics)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(label),
                          selected: _metric == id,
                          onSelected: (_) => setState(() => _metric = id),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          _Figure(latest == null ? '–' : '${num1(latest)} $unit', 'now'),
                          _Figure(
                            monthChange == null ? '–' : _signed(monthChange, unit),
                            'last 30 days',
                            color: monthChange == null ? null : c.onSurface,
                          ),
                          _Figure(
                            change == null ? '–' : _signed(change, unit),
                            series.isEmpty ? 'in total' : 'since ${_dayFmt.format(series.first.date)}',
                            color: change == null ? null : c.onSurface,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (series.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Text(
                            'No ${bodyLabel(_metric).toLowerCase()} logged yet. Tap Check in to add it.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: c.onSurfaceVariant),
                          ),
                        )
                      else
                        TrendChart(points: [for (final b in series) (b.date, b.value(_metric)!)], unit: unit),
                    ],
                  ),
                ),
              ),
              const Tip(
                'body-tip',
                'Weigh yourself in the morning, after the toilet and before eating, so the numbers compare. '
                    'Once a week is plenty for measurements.',
                icon: Icons.lightbulb_outline_rounded,
              ),
              if (entries.isNotEmpty) const SectionHeader('Check-ins'),
              for (final b in entries.reversed)
                Card(
                  child: ListTile(
                    title: Text(
                      DateFormat('EEE, d MMM y').format(b.date),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      [
                        for (final (id, label, u) in bodyMetrics)
                          if (b.value(id) != null) '$label ${num1(b.value(id)!)} $u',
                      ].join(' · '),
                    ),
                    trailing: const Icon(Icons.edit_outlined, size: 20),
                    onTap: () => _edit(context, ledger, b),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _edit(BuildContext context, Ledger ledger, [BodyEntry? entry]) async {
    final b = await showModalBottomSheet<BodyEntry>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _BodySheet(entry: entry, last: ledger.bodyByDate.lastOrNull),
    );
    if (b == null) return;
    await ref.read(ledgerProvider.notifier).saveBody(b);
    HapticFeedback.mediumImpact();
  }
}

/// The check-in form. It owns its text fields, so they live until the sheet
/// has finished closing.
class _BodySheet extends ConsumerStatefulWidget {
  final BodyEntry? entry;
  final BodyEntry? last;

  const _BodySheet({required this.entry, required this.last});

  @override
  ConsumerState<_BodySheet> createState() => _BodySheetState();
}

class _BodySheetState extends ConsumerState<_BodySheet> {
  late final fields = {
    for (final (id, _, _) in bodyMetrics)
      id: TextEditingController(text: widget.entry?.value(id) == null ? '' : num1(widget.entry!.value(id)!)),
  };
  late var date = widget.entry?.date ?? DateTime.now();

  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  double? _read(String id) {
    final v = double.tryParse(fields[id]!.text.replaceAll(',', '.').trim());
    return v == null || v <= 0 ? null : v;
  }

  void _save() {
    final b = BodyEntry(
      id: widget.entry?.id ?? newId(),
      date: date,
      weight: _read('weight'),
      waist: _read('waist'),
      chest: _read('chest'),
      arm: _read('arm'),
      thigh: _read('thigh'),
    );
    final any = [for (final (id, _, _) in bodyMetrics) b.value(id)].any((v) => v != null);
    Navigator.pop(context, any ? b : null);
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final last = widget.last;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              entry == null ? 'Check in' : 'Edit check-in',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Fill in what you measured. Leave the rest empty.',
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(DateFormat('EEE, d MMM y').format(date)),
              trailing: const Text('Change'),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                );
                if (d != null) setState(() => date = d);
              },
            ),
            for (final (id, label, unit) in bodyMetrics)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: TextField(
                  controller: fields[id],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                  decoration: InputDecoration(
                    labelText: '$label ($unit)',
                    hintText: last?.value(id) == null ? null : 'Last: ${num1(last!.value(id)!)}',
                    isDense: true,
                  ),
                ),
              ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _save, child: const Text('Save')),
            if (entry != null)
              TextButton(
                onPressed: () async {
                  await ref.read(ledgerProvider.notifier).deleteBody(entry.id);
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Delete check-in'),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Week

/// One week in the gym, as a card you can share.
class WeekScreen extends StatefulWidget {
  final DateTime? start;
  const WeekScreen({super.key, this.start});

  @override
  State<WeekScreen> createState() => _WeekScreenState();
}

class _WeekScreenState extends State<WeekScreen> {
  late DateTime _start = weekStart(widget.start ?? DateTime.now());
  final _card = GlobalKey();
  var _sharing = false;

  Future<void> _share(WeekSummary w) async {
    setState(() => _sharing = true);
    try {
      final boundary = _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/gym-week-${DateFormat('yyyy-MM-dd').format(w.start)}.png');
      await file.writeAsBytes(png!.buffer.asUint8List());
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: 'My week in the gym: ${w.days} workouts, ${_tonnes(w.volume)} moved 💪',
        ),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final thisWeek = weekStart(DateTime.now());
    return LedgerView(
      builder: (context, ledger) {
        final w = ledger.weekSummary(_start);
        final prev = ledger.weekSummary(_start.subtract(const Duration(days: 7)));
        final stats = ledger.gymStats(now: w.end.add(const Duration(days: 1)));
        return Scaffold(
          appBar: AppBar(title: const Text('Your week')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Week before',
                    onPressed: () => setState(() => _start = _start.subtract(const Duration(days: 7))),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Text(
                      _start == thisWeek ? 'This week' : '${_dayFmt.format(w.start)} – ${_dayFmt.format(w.end)}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Week after',
                    onPressed: _start == thisWeek
                        ? null
                        : () => setState(() => _start = _start.add(const Duration(days: 7))),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              RepaintBoundary(
                key: _card,
                child: _WeekCard(week: w, prev: prev, level: stats.level, title: stats.title, ledger: ledger),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _sharing || w.days == 0 ? null : () => _share(w),
                icon: const Icon(Icons.ios_share_rounded),
                label: Text(_sharing ? 'Getting it ready…' : 'Share as image'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _WeekCard extends StatelessWidget {
  final WeekSummary week;
  final WeekSummary prev;
  final int level;
  final String title;
  final Ledger ledger;
  const _WeekCard({
    required this.week,
    required this.prev,
    required this.level,
    required this.title,
    required this.ledger,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final w = week;
    const fg = Colors.white;
    final dim = Colors.white.withValues(alpha: .75);
    final trained = {
      for (final x in ledger.workouts)
        if (x.sets.isNotEmpty && !x.date.isBefore(w.start) && x.date.isBefore(w.end.add(const Duration(days: 1))))
          x.date.weekday,
    };
    String vsLast(num now, num before, String Function(num) f) {
      if (prev.days == 0) return '';
      final d = now - before;
      if (d == 0) return 'same as last week';
      return '${d > 0 ? '▲' : '▼'} ${f(d.abs())} vs last week';
    }

    Widget figure(String value, String label, String note) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(color: fg, fontSize: 26, fontWeight: FontWeight.w900),
          ),
          Text(label, style: TextStyle(color: dim, fontSize: 13)),
          if (note.isNotEmpty) Text(note, style: TextStyle(color: dim, fontSize: 11)),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [c.primary, Color.lerp(c.primary, Colors.black, .35)!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.fitness_center_rounded, color: fg, size: 20),
              const SizedBox(width: 8),
              Text(
                'MY WEEK IN THE GYM',
                style: TextStyle(color: dim, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  'Lv $level · $title',
                  style: const TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${_dayFmt.format(w.start)} – ${_dayFmt.format(w.end)}',
            style: const TextStyle(color: fg, fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (var d = 1; d <= 7; d++)
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: trained.contains(d) ? fg : Colors.white.withValues(alpha: .15),
                        ),
                        child: trained.contains(d) ? Icon(Icons.check_rounded, size: 18, color: c.primary) : null,
                      ),
                      const SizedBox(height: 4),
                      Text('MTWTFSS'[d - 1], style: TextStyle(color: dim, fontSize: 11)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              figure('${w.days}/$gymWeeklyTarget', 'workouts', vsLast(w.days, prev.days, (d) => '$d')),
              figure(_tonnes(w.volume), 'moved', vsLast(w.volume, prev.volume, (d) => _tonnes(d.toDouble()))),
            ],
          ),
          const SizedBox(height: 14),
          Row(children: [figure('${w.sets}', 'sets', ''), figure('+${w.xp}', 'XP earned', '')]),
          if (w.bestLifts.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              '🏆 New best${w.bestLifts.length == 1 ? '' : 's'}: ${w.bestLifts.toSet().join(', ')}',
              style: const TextStyle(color: fg, fontWeight: FontWeight.w600),
            ),
          ],
          if (w.topExercise != null) ...[
            const SizedBox(height: 6),
            Text('Most work: ${w.topExercise}', style: TextStyle(color: dim)),
          ],
          if (w.days == 0) ...[
            const SizedBox(height: 12),
            Text('No workouts logged this week.', style: TextStyle(color: dim)),
          ],
          const SizedBox(height: 14),
          Text(
            'DueTrack',
            style: TextStyle(color: dim, fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Reminders

/// Gym reminder settings, opened from the bell on the Gym screen.
Future<void> showGymReminders(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => const _GymReminders(),
);

class _GymReminders extends ConsumerStatefulWidget {
  const _GymReminders();

  @override
  ConsumerState<_GymReminders> createState() => _GymRemindersState();
}

class _GymRemindersState extends ConsumerState<_GymReminders> {
  bool? _allowed;

  @override
  void initState() {
    super.initState();
    NotificationService.instance.enabled().then((v) {
      if (mounted) setState(() => _allowed = v);
    });
  }

  Future<void> _edit(ReminderPrefs Function(ReminderPrefs) f) async {
    if (_allowed == false) {
      final ok = await NotificationService.instance.requestPermission();
      if (mounted) setState(() => _allowed = ok);
    }
    await ref.read(reminderPrefsProvider.notifier).change(f);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final p = ref.watch(reminderPrefsProvider).value ?? const ReminderPrefs();
    final time = TimeOfDay(hour: p.gymMinutes ~/ 60, minute: p.gymMinutes % 60);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Gym reminders', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            ),
            if (_allowed == false)
              ListTile(
                leading: Icon(Icons.notifications_off_outlined, color: c.error),
                title: const Text('Notifications are off'),
                subtitle: const Text('Allow them to get gym reminders'),
                trailing: TextButton(
                  onPressed: () async {
                    final ok = await NotificationService.instance.requestPermission();
                    if (mounted) setState(() => _allowed = ok);
                  },
                  child: const Text('Allow'),
                ),
              ),
            SwitchListTile(
              secondary: const Icon(Icons.fitness_center_rounded),
              title: const Text('Gym time'),
              subtitle: const Text("A nudge on days you haven't trained yet"),
              value: p.gym,
              onChanged: (v) => _edit((x) => x.copyWith(gym: v)),
            ),
            if (p.gym) ...[
              ListTile(
                leading: const Icon(Icons.schedule),
                title: const Text('Remind me at'),
                trailing: Text(
                  time.format(context),
                  style: TextStyle(color: c.primary, fontWeight: FontWeight.w700),
                ),
                onTap: () async {
                  final t = await showTimePicker(context: context, initialTime: time);
                  if (t != null) await _edit((x) => x.copyWith(gymMinutes: t.hour * 60 + t.minute));
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Text('Rest day (no nudge)', style: TextStyle(color: c.onSurfaceVariant)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (var d = 1; d <= 7; d++)
                      ChoiceChip(
                        label: Text(['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d - 1]),
                        selected: p.restDay == d,
                        onSelected: (on) => _edit((x) => x.copyWith(restDay: on ? d : 0)),
                      ),
                  ],
                ),
              ),
            ],
            SwitchListTile(
              secondary: const Icon(Icons.local_fire_department_rounded),
              title: const Text('Streak warning'),
              subtitle: const Text('At 9 PM, the evening before your streak would end'),
              value: p.streakAlert,
              onChanged: (v) => _edit((x) => x.copyWith(streakAlert: v)),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.insights_rounded),
              title: const Text('Weekly summary'),
              subtitle: const Text('Sunday at 8 PM, your week in the gym'),
              value: p.weekly,
              onChanged: (v) => _edit((x) => x.copyWith(weekly: v)),
            ),
          ],
        ),
      ),
    );
  }
}
