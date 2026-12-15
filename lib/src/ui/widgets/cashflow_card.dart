import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../../sheets/cashflow.dart';
import '../screens/diary_screen.dart';
import '../theme.dart';
import 'motion.dart';

/// Salary minus EMIs minus what you've spent: what's left until payday.
class CashFlowCard extends ConsumerWidget {
  final Ledger ledger;
  const CashFlowCard({super.key, required this.ledger});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final salary = ref.watch(salaryProvider);
    if (salary == null) {
      return Card(
        margin: const EdgeInsets.only(top: 12),
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
          leading: CircleAvatar(
            backgroundColor: c.primaryContainer,
            child: Icon(Icons.account_balance_wallet_rounded, color: c.onPrimaryContainer),
          ),
          title: const Text('Add your salary', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('See what\'s left to spend after EMIs, until payday'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => editSalary(context, ref),
        ),
      );
    }
    final now = DateTime.now();
    final got = ref.watch(receivedProvider);
    final f = cashFlow(salary, ledger, ref.watch(spendEntriesProvider) ?? const [], now, received: got);
    final gotHere = [
      for (final r in got)
        if (!DateTime(r.date.year, r.date.month, r.date.day).isBefore(f.start)) r,
    ];
    final short = f.free < 0;
    final safe = safeToday(f);
    final over = safe.left < 0;
    const emiColor = Color(0xFFE8890C);
    const green = Color(0xFF22A06B);
    final total = f.salary + f.received <= 0 ? 1.0 : f.salary + f.received;
    double share(double v) => (v / total).clamp(0.0, 1.0);

    Widget seg(double v, Color color) => v <= 0
        ? const SizedBox.shrink()
        : Expanded(
            flex: (share(v) * 1000).round().clamp(1, 1000),
            child: Container(color: color),
          );
    Widget row(Color color, String label, String value, {String? note, VoidCallback? onTap}) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                note ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.onSurfaceVariant.withValues(alpha: .7), fontSize: 12),
              ),
            ),
            Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, fontFeatures: tabular),
            ),
            if (onTap != null) Icon(Icons.chevron_right_rounded, size: 16, color: c.onSurfaceVariant),
          ],
        ),
      ),
    );

    return FadeSlideIn(
      index: 1,
      child: Card(
        margin: const EdgeInsets.only(top: 12),
        child: InkWell(
          onTap: () => editSalary(context, ref),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.account_balance_wallet_rounded, size: 18, color: c.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Till payday · ${DateFormat('d MMM').format(f.end)}',
                        style: TextStyle(color: c.onSurfaceVariant, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: c.primary.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        f.daysLeft == 1 ? '1 day' : '${f.daysLeft} days',
                        style: TextStyle(color: c.primary, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  short ? 'Short by' : 'Left to spend',
                  style: TextStyle(color: short ? c.error : c.onSurfaceVariant, fontSize: 13),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: CountUp(
                    value: f.free.abs().roundToDouble(),
                    format: (v) => money(v.roundToDouble()),
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.5,
                      color: short ? c.error : null,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
                if (short)
                  Text(
                    'EMIs and spending are more than what came in. Cut back or move money in.',
                    style: TextStyle(color: c.error, fontSize: 12),
                  )
                else
                  Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: (over ? c.error : green).withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.today_rounded, size: 16, color: over ? c.error : green),
                            const SizedBox(width: 6),
                            Text(
                              'Safe to spend today',
                              style: TextStyle(color: c.onSurfaceVariant, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            const Spacer(),
                            Text(
                              over
                                  ? '${money((-safe.left).roundToDouble())} over'
                                  : '${money(safe.left.floorToDouble())} left',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: over ? c.error : green,
                                fontFeatures: tabular,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: safe.daily <= 0 ? 1 : (safe.spent / safe.daily).clamp(0.0, 1.0),
                            minHeight: 6,
                            color: over ? c.error : green,
                            backgroundColor: (over ? c.error : green).withValues(alpha: .15),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${money(safe.spent.roundToDouble())} spent of ${money(safe.daily.floorToDouble())} · '
                          '${f.daysLeft <= 1 ? 'payday tomorrow' : '${f.daysLeft} days to payday'}',
                          style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: SizedBox(
                    height: 10,
                    child: Row(
                      children: [
                        seg(f.emis, emiColor),
                        if (f.emis > 0 && f.spent > 0) const SizedBox(width: 2),
                        seg(f.spent, c.primary),
                        if (f.free > 0) const SizedBox(width: 2),
                        seg(f.free, green.withValues(alpha: .35)),
                        if (f.emis + f.spent <= 0 && f.free <= 0) Expanded(child: Container(color: c.outlineVariant)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                row(
                  c.onSurfaceVariant.withValues(alpha: .4),
                  'Salary',
                  money(f.salary),
                  note: 'on the ${_ordinal(salary.payday)}',
                ),
                if (f.received > 0)
                  row(
                    green,
                    'Received',
                    '+ ${money(f.received.roundToDouble())}',
                    note: {for (final r in gotHere) r.from}.join(', '),
                    onTap: () => showReceived(context, ref, f.start),
                  ),
                row(
                  emiColor,
                  'EMIs',
                  '− ${money(f.emis.roundToDouble())}',
                  note: f.emisLeft < .01 ? 'all paid' : '${money(f.emisLeft.roundToDouble())} still to pay',
                ),
                row(
                  c.primary,
                  'Spent',
                  '− ${money(f.spent.roundToDouble())}',
                  note: 'since ${DateFormat('d MMM').format(f.start)}',
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => addReceived(context, ref),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Money received'),
                  ),
                ),
              ],
            ),
          ),
        ),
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

/// Asks for take-home salary and payday. Empty amount removes it.
Future<void> editSalary(BuildContext context, WidgetRef ref) async {
  final current = ref.read(salaryProvider);
  final amount = TextEditingController(text: current == null ? '' : current.amount.round().toString());
  final day = TextEditingController(text: current == null ? '1' : '${current.payday}');
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Your salary'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Take-home pay each month, and the day it reaches your account. Stays on this phone.'),
          const SizedBox(height: 14),
          TextField(
            controller: amount,
            autofocus: current == null,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Salary', prefixText: '₹ ', hintText: '120000'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: day,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Payday (day of month)', hintText: '1'),
          ),
        ],
      ),
      actions: [
        if (current != null)
          TextButton(
            onPressed: () {
              amount.clear();
              Navigator.pop(c, true);
            },
            child: const Text('Remove'),
          ),
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
      ],
    ),
  );
  if (ok != true) return;
  final a = double.tryParse(amount.text.replaceAll(RegExp(r'[^0-9.]'), ''));
  final d = int.tryParse(day.text.trim()) ?? 1;
  await ref.read(salaryProvider.notifier).set(a == null ? null : (amount: a, payday: d));
}

/// Logs cash or a transfer you got from someone (family, a refund, ...).
Future<void> addReceived(BuildContext context, WidgetRef ref) async {
  final amount = TextEditingController();
  final from = TextEditingController();
  var date = DateTime.now();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Money received'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Cash or a transfer you got. It adds to what you can spend till payday.'),
            const SizedBox(height: 14),
            TextField(
              controller: amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ ', hintText: '5000'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: from,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'From', hintText: 'Mom'),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (final who in const ['Mom', 'Sister', 'Cash'])
                  ActionChip(label: Text(who), onPressed: () => set(() => from.text = who)),
              ],
            ),
            const SizedBox(height: 4),
            TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              icon: const Icon(Icons.event_rounded, size: 18),
              label: Text(DateUtils.isSameDay(date, DateTime.now()) ? 'Today' : DateFormat('d MMM').format(date)),
              onPressed: () async {
                final d = await showDatePicker(
                  context: c,
                  initialDate: date,
                  firstDate: DateTime.now().subtract(const Duration(days: 62)),
                  lastDate: DateTime.now(),
                );
                if (d != null) set(() => date = d);
              },
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (ok != true) return;
  final a = double.tryParse(amount.text.replaceAll(RegExp(r'[^0-9.]'), ''));
  if (a == null || a <= 0) return;
  final who = from.text.trim().isEmpty ? 'Cash' : from.text.trim();
  await ref.read(receivedProvider.notifier).add(a, who, date);
}

/// This pay cycle's received money, with delete.
Future<void> showReceived(BuildContext context, WidgetRef ref, DateTime since) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (c) => Consumer(
    builder: (c, ref, _) {
      final list = [
        for (final r in ref.watch(receivedProvider))
          if (!DateTime(r.date.year, r.date.month, r.date.day).isBefore(since)) r,
      ];
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Received since ${DateFormat('d MMM').format(since)}',
                style: Theme.of(c).textTheme.titleMedium,
              ),
            ),
            if (list.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('Nothing here now.')),
            for (final r in list)
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0x2622A06B),
                  child: Icon(Icons.south_west_rounded, color: Color(0xFF22A06B), size: 20),
                ),
                title: Text(r.from),
                subtitle: Text(DateFormat('EEE, d MMM').format(r.date)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('+ ${money(r.amount)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () {
                        ref.read(receivedProvider.notifier).remove(r.id);
                        if (list.length == 1) Navigator.pop(c);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Removed ${money(r.amount)} from ${r.from}'),
                            persist: false,
                            action: SnackBarAction(
                              label: 'Undo',
                              onPressed: () => ref.read(receivedProvider.notifier).restore(r),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  ),
);
