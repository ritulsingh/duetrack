import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import 'sheets.dart';

/// One payment: a big countdown to the due date, how much of it is paid,
/// and quick actions.
class DueScreen extends ConsumerWidget {
  final String id;
  const DueScreen({super.key, required this.id});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LedgerView(
      builder: (context, ledger) {
        final due = ledger.due(id);
        if (due == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(icon: Icons.error_outline, title: 'This payment was removed.'),
          );
        }
        final c = Theme.of(context).colorScheme;
        final account = ledger.account(due.accountId);
        final status = ledger.statusOf(due);
        final isPaid = status == DueStatus.paid;
        final paid = ledger.paidFor(id);
        final left = ledger.remainingFor(due);
        final s = statusStyle(status, c);
        final days = DateUtils.dateOnly(due.dueDate).difference(DateUtils.dateOnly(DateTime.now())).inDays;
        final payments = ledger.payments.where((p) => p.dueId == id).toList()
          ..sort((a, b) => b.paidOn.compareTo(a.paidOn));

        return Scaffold(
          appBar: AppBar(
            title: Text(account?.name ?? 'Payment', overflow: TextOverflow.ellipsis),
            actions: [
              if (account != null)
                TextButton(onPressed: () => context.push('/account/${account.id}'), child: const Text('View loan')),
              IconButton(
                tooltip: 'Edit amount or date',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => showModalBottomSheet(
                  context: context,
                  useRootNavigator: true,
                  isScrollControlled: true,
                  builder: (_) => _DueEditor(due: due),
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              FadeSlideIn(
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(color: c.surfaceContainerLow, borderRadius: BorderRadius.circular(24)),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: c.surfaceContainerHigh, shape: BoxShape.circle),
                            child: Text(
                              (account?.name ?? '?').characters.first.toUpperCase(),
                              style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700, fontSize: 18),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              due.title,
                              style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: s.color.withValues(alpha: .14),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              s.label,
                              style: TextStyle(color: s.color, fontWeight: FontWeight.w700, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      ProgressRing(
                        value: due.amount == 0 ? 1 : paid / due.amount,
                        size: 170,
                        stroke: 14,
                        color: isPaid ? const Color(0xFF22A06B) : (status == DueStatus.overdue ? c.error : c.primary),
                        track: c.surfaceContainerHighest,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isPaid)
                              const Icon(Icons.check_rounded, color: Color(0xFF22A06B), size: 56)
                            else ...[
                              Text(
                                days < 0 ? '${-days}' : (days == 0 ? 'Today' : '$days'),
                                style: TextStyle(
                                  color: c.onSurface,
                                  fontSize: 40,
                                  fontWeight: FontWeight.w700,
                                  height: 1,
                                ),
                              ),
                              if (days != 0)
                                Text(
                                  days < 0
                                      ? (days == -1 ? 'day late' : 'days late')
                                      : (days == 1 ? 'day left' : 'days left'),
                                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                                ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      CountUp(
                        value: isPaid ? due.amount : left,
                        format: money,
                        style: TextStyle(
                          color: c.onSurface,
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1,
                        ),
                      ),
                      Text(
                        isPaid ? 'Paid in full' : 'due ${DateFormat('EEEE, d MMM yyyy').format(due.dueDate)}',
                        style: TextStyle(color: c.onSurfaceVariant),
                      ),
                      if (paid > 0 && !isPaid || due.minimumDue != null) ...[
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            if (paid > 0 && !isPaid) _chip('${money(paid)} paid of ${money(due.amount)}'),
                            if (due.minimumDue != null) _chip('Minimum ${money(due.minimumDue!)}'),
                            if (!due.allowPartial) _chip('Full payment only'),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (!isPaid) ...[
                const SizedBox(height: 16),
                FadeSlideIn(
                  index: 1,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                    onPressed: () => quickPay(context, ref, ledger, due),
                    icon: const Icon(Icons.check_rounded),
                    label: Text('Mark ${money(left)} as paid'),
                  ),
                ),
                if (due.allowPartial) ...[
                  const SizedBox(height: 10),
                  FadeSlideIn(
                    index: 2,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      onPressed: () => showPaymentSheet(context, dueId: id),
                      icon: const Icon(Icons.payments_outlined),
                      label: const Text('Pay part of it'),
                    ),
                  ),
                ],
              ],
              const SectionHeader('Payment history'),
              if (payments.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Icon(Icons.receipt_long_outlined, color: c.onSurfaceVariant),
                        const SizedBox(width: 12),
                        Text('No payments yet', style: TextStyle(color: c.onSurfaceVariant)),
                      ],
                    ),
                  ),
                )
              else
                Card(
                  child: Column(
                    children: [
                      for (final (i, p) in payments.indexed)
                        FadeSlideIn(
                          index: i,
                          child: ListTile(
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: const Color(0xFF22A06B).withValues(alpha: .15),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.check_rounded, color: Color(0xFF22A06B), size: 20),
                            ),
                            title: Text(
                              money(p.amount),
                              style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabular),
                            ),
                            subtitle: Text(DateFormat('d MMM yyyy').format(p.paidOn)),
                            trailing: IconButton(
                              tooltip: 'Undo payment',
                              icon: const Icon(Icons.undo_rounded),
                              onPressed: () => ref.read(ledgerProvider.notifier).deletePayment(p.id),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _chip(String t) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(color: Colors.grey.withValues(alpha: .15), borderRadius: BorderRadius.circular(99)),
    child: Text(t, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
  );
}

/// Bottom sheet to change one EMI's amount or due date, e.g. when the
/// lender's last EMI is smaller than the rest.
class _DueEditor extends ConsumerStatefulWidget {
  final Due due;
  const _DueEditor({required this.due});

  @override
  ConsumerState<_DueEditor> createState() => _DueEditorState();
}

class _DueEditorState extends ConsumerState<_DueEditor> {
  late final _amount = TextEditingController(
    text: widget.due.amount == widget.due.amount.roundToDouble()
        ? widget.due.amount.round().toString()
        : widget.due.amount.toStringAsFixed(2),
  );
  late DateTime _date = widget.due.dueDate;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = double.tryParse(_amount.text.replaceAll(',', '').trim());
    try {
      await ref.read(ledgerProvider.notifier).updateDue(widget.due.id, amount: v ?? 0, dueDate: _date);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Edit ${widget.due.title}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ '),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), alignment: Alignment.centerLeft),
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text('Due on ${DateFormat('d MMM y').format(_date)}'),
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2015),
                  lastDate: DateTime(2100),
                );
                if (d != null) setState(() => _date = d);
              },
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
