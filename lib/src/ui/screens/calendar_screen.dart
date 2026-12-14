import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

/// A month view where each day shows how much is due, plus every payment of
/// the month listed below (tap a day to see only that day).
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _selected;

  void _shift(int by) => setState(() {
    _month = DateTime(_month.year, _month.month + by);
    _selected = null;
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final isThisMonth = _month.year == now.year && _month.month == now.month;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar'),
        actions: [
          if (!isThisMonth)
            TextButton(
              onPressed: () => setState(() {
                _month = DateTime(now.year, now.month);
                _selected = null;
              }),
              child: const Text('Today'),
            ),
        ],
      ),
      body: LedgerView(
        builder: (context, ledger) {
          final monthDues =
              ledger.dues.where((d) => d.dueDate.year == _month.year && d.dueDate.month == _month.month).toList()
                ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
          final scheduled = monthDues.where((d) => d.title != 'Paid before DueTrack').toList();
          final total = scheduled.fold(0.0, (s, d) => s + d.amount);
          final left = scheduled.fold(0.0, (s, d) => s + ledger.remainingFor(d));
          final sel = _selected;
          final inView = sel == null ? scheduled : scheduled.where((d) => DateUtils.isSameDay(d.dueDate, sel)).toList();
          // Still to pay first; paid ones move to their own list below.
          final shown = inView.where((d) => !ledger.isPaid(d)).toList();
          final paidShown = inView.where(ledger.isPaid).toList();

          return GestureDetector(
            // Swipe left/right to change month.
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v < -200) _shift(1);
              if (v > 200) _shift(-1);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 170),
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous month',
                      onPressed: () => _shift(-1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            DateFormat('MMMM yyyy').format(_month),
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            total == 0
                                ? 'Nothing due'
                                : left < .01
                                ? 'All ${money(total.roundToDouble())} paid'
                                : '${money(left.roundToDouble())} left of ${money(total.roundToDouble())}',
                            style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next month',
                      onPressed: () => _shift(1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                AnimatedSwitcher(
                  duration: Motion.medium,
                  switchInCurve: Motion.curve,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(scale: Tween(begin: .97, end: 1.0).animate(a), child: child),
                  ),
                  child: _MonthGrid(
                    key: ValueKey(_month),
                    ledger: ledger,
                    month: _month,
                    selected: sel,
                    onSelect: (d) => setState(() => _selected = sel != null && DateUtils.isSameDay(sel, d) ? null : d),
                  ),
                ),
                const SizedBox(height: 8),
                _Legend(),
                SectionHeader(
                  sel == null ? 'All payments this month' : DateFormat('EEEE, d MMMM').format(sel),
                  trailing: sel == null
                      ? null
                      : TextButton(onPressed: () => setState(() => _selected = null), child: const Text('Show all')),
                ),
                if (shown.isEmpty)
                  EmptyState(
                    icon: Icons.event_available_outlined,
                    title: paidShown.isNotEmpty
                        ? 'All paid 🎉'
                        : sel == null
                        ? 'Nothing due this month'
                        : 'Nothing due on this day',
                  )
                else
                  for (final (i, d) in shown.indexed)
                    DueTile(key: ValueKey('${sel?.day}-${d.id}'), ledger: ledger, due: d, showPay: true, index: i),
                if (paidShown.isNotEmpty) ...[
                  SectionHeader('Paid · ${paidShown.length}'),
                  for (final (i, d) in paidShown.indexed)
                    DueTile(key: ValueKey('paid-${sel?.day}-${d.id}'), ledger: ledger, due: d, index: i),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    Widget dot(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
      ],
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 14,
      children: [dot(c.primary, 'Due'), dot(c.error, 'Overdue'), dot(Colors.green.shade600, 'Paid')],
    );
  }
}

class _MonthGrid extends StatelessWidget {
  final Ledger ledger;
  final DateTime month;
  final DateTime? selected;
  final ValueChanged<DateTime> onSelect;
  const _MonthGrid({
    super.key,
    required this.ledger,
    required this.month,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final today = DateUtils.dateOnly(DateTime.now());
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final lead = DateTime(month.year, month.month, 1).weekday - 1; // Monday first
    const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
        child: Column(
          children: [
            Row(
              children: [
                for (final l in labels)
                  Expanded(
                    child: Center(
                      child: Text(
                        l,
                        style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.w600, fontSize: 12),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: .78,
              children: [
                for (var i = 0; i < lead; i++) const SizedBox(),
                for (var d = 1; d <= days; d++) _cell(context, DateTime(month.year, month.month, d), today),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, DateTime day, DateTime today) {
    final c = Theme.of(context).colorScheme;
    final dues = ledger.duesOn(day).where((d) => d.title != 'Paid before DueTrack').toList();
    final isSel = selected != null && DateUtils.isSameDay(day, selected);
    final isToday = day == today;
    Color? color;
    String? amount;
    var allPaid = false;
    if (dues.isNotEmpty) {
      final statuses = dues.map(ledger.statusOf).toSet();
      allPaid = statuses.every((s) => s == DueStatus.paid);
      color = statuses.contains(DueStatus.overdue) ? c.error : (allPaid ? Colors.green.shade600 : c.primary);
      // Only what's still to pay; a fully paid day just gets a tick.
      final sum = dues.fold(0.0, (s, d) => s + ledger.remainingFor(d));
      amount = allPaid
          ? null
          : sum >= 100000
          ? '${(sum / 100000).toStringAsFixed(1)}L'
          : sum >= 1000
          ? '${(sum / 1000).toStringAsFixed(sum >= 10000 ? 0 : 1)}k'
          : sum.round().toString();
    }
    return Padding(
      padding: const EdgeInsets.all(2),
      child: AnimatedContainer(
        duration: Motion.fast,
        decoration: BoxDecoration(
          color: isSel ? c.primary : (color?.withValues(alpha: .14) ?? Colors.transparent),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onSelect(day),
            child: Container(
              decoration: isToday && !isSel
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.primary, width: 1.5),
                    )
                  : null,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${day.day}',
                    style: TextStyle(
                      color: isSel ? c.onPrimary : null,
                      fontWeight: dues.isNotEmpty || isToday ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                  if (allPaid)
                    Icon(Icons.check_rounded, size: 14, color: isSel ? c.onPrimary : color)
                  else if (amount != null)
                    Text(
                      amount,
                      maxLines: 1,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: isSel ? c.onPrimary : color),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
