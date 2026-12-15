import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../theme.dart';
import 'motion.dart';
import 'sheet_style.dart';

/// Short amounts for tight spaces: ₹5.2L, ₹38k.
String compactMoney(double v) {
  if (v >= 10000000) return '₹${(v / 10000000).toStringAsFixed(1)}Cr';
  if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(v >= 9995000 ? 0 : 1)}L';
  if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1)}k';
  return '₹${v.round()}';
}

bool _real(Due d) => d.title != 'Paid before DueTrack';

/// Distinct chart colours: loans ranked by what's owed, one palette colour
/// each, so two loans never share a colour.
Map<String, Color> lenderColors(Ledger ledger) {
  final ranked = [...ledger.accounts]
    ..sort((a, b) => ledger.outstandingFor(b.id).compareTo(ledger.outstandingFor(a.id)));
  return {for (final (i, a) in ranked.indexed) a.id: chartPalette[i % chartPalette.length]};
}

/// A circular progress ring that sweeps to [value] (0–1), with a child in
/// the middle.
class ProgressRing extends StatelessWidget {
  final double value;
  final double size;
  final double stroke;
  final Color color;
  final Color track;
  final Widget? child;
  const ProgressRing({
    super.key,
    required this.value,
    required this.color,
    required this.track,
    this.size = 96,
    this.stroke = 10,
    this.child,
  });

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value.clamp(0.0, 1.0)),
    duration: const Duration(milliseconds: 900),
    curve: Motion.curve,
    builder: (_, v, child) => SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(v, color, track, stroke),
        child: Center(child: child),
      ),
    ),
    child: child,
  );
}

class _RingPainter extends CustomPainter {
  final double v;
  final Color color, track;
  final double stroke;
  _RingPainter(this.v, this.color, this.track, this.stroke);

  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromLTWH(stroke / 2, stroke / 2, s.width - stroke, s.height - stroke);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    c.drawArc(r, 0, math.pi * 2, false, p..color = track);
    if (v > 0) c.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color || o.track != track;
}

/// Total EMIs due in each of the next 12 months, so you can see when
/// payments drop as loans finish.
class MonthlyOutgoChart extends StatefulWidget {
  final Ledger ledger;
  const MonthlyOutgoChart({super.key, required this.ledger});

  @override
  State<MonthlyOutgoChart> createState() => _MonthlyOutgoChartState();
}

class _MonthlyOutgoChartState extends State<MonthlyOutgoChart> {
  int? _touched;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final months = [for (var i = 0; i < 12; i++) DateTime(now.year, now.month + i)];
    final totals = [
      for (final m in months)
        widget.ledger.dues
            .where((d) => _real(d) && d.dueDate.year == m.year && d.dueDate.month == m.month)
            .fold(0.0, (s, d) => s + d.amount),
    ];
    final maxY = totals.fold(0.0, math.max);
    if (maxY == 0) return const SizedBox.shrink();
    final shown = _touched ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat('MMMM yyyy').format(months[shown]),
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                  ),
                  Text(
                    money(totals[shown].roundToDouble()),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, fontFeatures: tabular),
                  ),
                ],
              ),
            ),
            if (totals.last < totals.first)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF22A06B).withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '↓ ${compactMoney(totals.first - totals.last)}/mo in a year',
                  style: const TextStyle(color: Color(0xFF22A06B), fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 150,
          child: BarChart(
            BarChartData(
              maxY: maxY * 1.15,
              alignment: BarChartAlignment.spaceBetween,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: maxY / 2,
                getDrawingHorizontalLine: (_) => FlLine(color: c.outlineVariant, strokeWidth: 1, dashArray: [4, 4]),
              ),
              borderData: FlBorderData(show: false),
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
                        DateFormat('MMM').format(months[v.toInt()]).substring(0, 1),
                        style: TextStyle(
                          fontSize: 11,
                          color: v.toInt() == shown ? c.primary : c.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                enabled: true,
                handleBuiltInTouches: false,
                touchCallback: (e, r) {
                  if (r?.spot != null && e.isInterestedForInteractions) {
                    setState(() => _touched = r!.spot!.touchedBarGroupIndex);
                  }
                },
              ),
              barGroups: [
                for (var i = 0; i < 12; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: totals[i],
                        width: 16,
                        borderRadius: BorderRadius.circular(6),
                        gradient: i == shown
                            ? const LinearGradient(
                                colors: [brandAccent, brand],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              )
                            : null,
                        color: i == shown ? null : c.primary.withValues(alpha: .28),
                      ),
                    ],
                  ),
              ],
            ),
            duration: Motion.medium,
          ),
        ),
      ],
    );
  }
}

/// Share of the money still owed, per lender.
class OwedDonut extends StatelessWidget {
  final Ledger ledger;
  const OwedDonut({super.key, required this.ledger});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final parts = [
      for (final a in ledger.accounts)
        if (ledger.outstandingFor(a.id) > 0) (a, ledger.outstandingFor(a.id)),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    final total = parts.fold(0.0, (s, p) => s + p.$2);
    if (total == 0) return const SizedBox.shrink();
    final colors = lenderColors(ledger);
    return Row(
      children: [
        SizedBox.square(
          dimension: 130,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 44,
                  startDegreeOffset: -90,
                  sections: [
                    for (final (a, v) in parts)
                      PieChartSectionData(value: v, color: colors[a.id], radius: 18, showTitle: false),
                  ],
                ),
                duration: Motion.slow,
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(compactMoney(total), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                  Text('owed', style: TextStyle(color: c.onSurfaceVariant, fontSize: 11)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (a, v) in parts.length <= 7 ? parts : parts.take(6))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: colors[a.id], borderRadius: BorderRadius.circular(3)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          a.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      Text(
                        '${(v / total * 100).round()}%',
                        style: TextStyle(color: c.onSurfaceVariant, fontSize: 12, fontFeatures: tabular),
                      ),
                    ],
                  ),
                ),
              if (parts.length > 7)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    '+${parts.length - 6} more · '
                    '${(parts.skip(6).fold(0.0, (t, p) => t + p.$2) / total * 100).round()}%',
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// When each loan ends, as bars on a timeline, and the date you'll be
/// debt-free.
class PayoffTimeline extends StatelessWidget {
  final Ledger ledger;
  const PayoffTimeline({super.key, required this.ledger});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final today = DateUtils.dateOnly(DateTime.now());
    final rows = <(Account, DateTime, double)>[];
    for (final a in ledger.accounts) {
      final open = ledger.duesFor(a.id).where((d) => _real(d) && !ledger.isPaid(d)).toList();
      if (open.isEmpty) continue;
      final dues = ledger.duesFor(a.id).where(_real).toList();
      final paid = dues.where(ledger.isPaid).length;
      rows.add((a, open.last.dueDate, dues.isEmpty ? 0 : paid / dues.length));
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    rows.sort((x, y) => x.$2.compareTo(y.$2));
    final colors = lenderColors(ledger);
    final end = rows.last.$2;
    final span = math.max(1, end.difference(today).inDays);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.flag_rounded, color: Color(0xFF22A06B), size: 20),
            const SizedBox(width: 6),
            Text(
              'Debt-free by ${DateFormat('MMM yyyy').format(end)}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
          ],
        ),
        Text(
          '${(end.difference(today).inDays / 30.4).round()} months to go',
          style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
        ),
        const SizedBox(height: 14),
        for (final (i, (a, last, _)) in rows.indexed)
          FadeSlideIn(
            index: i,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => context.push('/account/${a.id}'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 104,
                      child: Text(
                        a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (_, box) {
                          final w = box.maxWidth * (last.difference(today).inDays / span).clamp(.04, 1.0);
                          return Align(
                            alignment: Alignment.centerLeft,
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: w),
                              duration: Motion.slow,
                              curve: Motion.curve,
                              builder: (_, v, _) => Container(
                                width: v,
                                height: 14,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(99),
                                  gradient: LinearGradient(
                                    colors: [colors[a.id]!.withValues(alpha: .55), colors[a.id]!],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 56,
                      child: Text(
                        DateFormat("MMM ''yy").format(last),
                        textAlign: TextAlign.right,
                        style: TextStyle(color: c.onSurfaceVariant, fontSize: 12, fontFeatures: tabular),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// How the balance on one loan falls over its schedule, with today marked.
class BalanceChart extends StatelessWidget {
  final Ledger ledger;
  final Account account;
  const BalanceChart({super.key, required this.ledger, required this.account});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dues = ledger.duesFor(account.id).where(_real).toList();
    if (dues.length < 3) return const SizedBox.shrink();
    final total = dues.fold(0.0, (s, d) => s + d.amount);
    var left = total;
    final spots = <FlSpot>[FlSpot(0, total)];
    for (var i = 0; i < dues.length; i++) {
      left -= dues[i].amount;
      spots.add(FlSpot(i + 1.0, math.max(0, left)));
    }
    final paid = dues.where(ledger.isPaid).length.toDouble();
    final color = colorFor(account.name);
    return SizedBox(
      height: 160,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: total * 1.05,
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: total / 2,
            getDrawingHorizontalLine: (_) => FlLine(color: c.outlineVariant, strokeWidth: 1, dashArray: [4, 4]),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                interval: total / 2,
                getTitlesWidget: (v, _) => v > total + 1
                    ? const SizedBox.shrink() // the chart's top edge, just above the total
                    : Text(compactMoney(v), style: TextStyle(fontSize: 10, color: c.onSurfaceVariant)),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                interval: math.max(1, (dues.length / 4).floorToDouble()),
                getTitlesWidget: (v, _) {
                  final i = v.toInt() - 1;
                  if (i < 0 || i >= dues.length) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      DateFormat("MMM ''yy").format(dues[i].dueDate),
                      style: TextStyle(fontSize: 10, color: c.onSurfaceVariant),
                    ),
                  );
                },
              ),
            ),
          ),
          extraLinesData: ExtraLinesData(
            verticalLines: [
              VerticalLine(
                x: paid,
                color: c.onSurfaceVariant.withValues(alpha: .6),
                strokeWidth: 1,
                dashArray: [3, 3],
                label: VerticalLineLabel(
                  show: true,
                  alignment: Alignment.topRight,
                  style: TextStyle(fontSize: 10, color: c.onSurfaceVariant, fontWeight: FontWeight.w700),
                  labelResolver: (_) => 'Now',
                ),
              ),
            ],
          ),
          lineTouchData: const LineTouchData(enabled: false),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              curveSmoothness: .2,
              color: color,
              barWidth: 3,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: true,
                checkToShowDot: (s, _) => s.x == paid,
                getDotPainter: (_, _, _, _) =>
                    FlDotCirclePainter(radius: 5, color: color, strokeWidth: 2, strokeColor: Colors.white),
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  colors: [color.withValues(alpha: .35), color.withValues(alpha: 0)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ],
        ),
        duration: Motion.slow,
      ),
    );
  }
}

/// Horizontal cards for the next payments, each showing the date big.
class UpcomingStrip extends StatelessWidget {
  final Ledger ledger;
  final List<Due> dues;
  const UpcomingStrip({super.key, required this.ledger, required this.dues});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SizedBox(
      height: 126,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: dues.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final d = dues[i];
          final a = ledger.account(d.accountId);
          final status = ledger.statusOf(d);
          final s = statusStyle(status, c);
          final hot = status == DueStatus.overdue || status == DueStatus.dueToday || status == DueStatus.dueSoon;
          final color = colorFor(a?.name ?? '');
          return FadeSlideIn(
            index: i,
            child: Pressable(
              child: Material(
                color: c.surfaceContainerLow,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => context.push('/due/${d.id}'),
                  child: Container(
                    width: 124,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: hot ? s.color.withValues(alpha: .6) : c.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '${d.dueDate.day}',
                              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              DateFormat('MMM').format(d.dueDate),
                              style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        Text(
                          DateFormat('EEEE').format(d.dueDate),
                          style: TextStyle(color: hot ? s.color : c.onSurfaceVariant, fontSize: 12),
                        ),
                        const Spacer(),
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                a?.name ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          money(ledger.remainingFor(d).roundToDouble()),
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, fontFeatures: tabular),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
