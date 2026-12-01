import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'sheets.dart';

class DueScreen extends ConsumerWidget {
  final String id;
  const DueScreen({super.key, required this.id});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LedgerView(builder: (context, ledger) {
      final due = ledger.due(id);
      if (due == null) {
        return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.error_outline, title: 'Due unavailable.'));
      }
      final c = Theme.of(context).colorScheme;
      final account = ledger.account(due.accountId);
      final status = ledger.statusOf(due);
      final paid = ledger.paidFor(id);
      final payments = ledger.payments.where((p) => p.dueId == id).toList()..sort((a, b) => b.paidOn.compareTo(a.paidOn));
      return Scaffold(
        appBar: AppBar(title: Text(due.title)),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: InkWell(
                      onTap: account == null ? null : () => context.push('/account/${account.id}'),
                      child: Text(account?.name ?? '', style: TextStyle(color: c.primary, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  StatusPill(status),
                ]),
                const SizedBox(height: 10),
                Text(money(ledger.remainingFor(due)), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
                Text(status == DueStatus.paid ? 'Fully paid' : 'still to pay · due ${shortDate(due.dueDate)}',
                    style: TextStyle(color: c.onSurfaceVariant)),
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: due.amount == 0 ? 1 : (paid / due.amount).clamp(0, 1),
                    minHeight: 10,
                    backgroundColor: c.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 8),
                Text('${money(paid)} paid of ${money(due.amount)}'
                    '${due.minimumDue != null ? ' · minimum ${money(due.minimumDue!)}' : ''}'),
                if (!due.allowPartial) ...[
                  const SizedBox(height: 8),
                  Text('Full payment only', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                ],
              ]),
            ),
          ),
          if (status != DueStatus.paid) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () async {
                final ok = await confirm(context,
                    title: 'Mark as paid?',
                    message: 'Records a payment of ${money(ledger.remainingFor(due))} today.',
                    action: 'Mark as paid');
                if (ok) await ref.read(ledgerProvider.notifier).markPaid(id);
              },
              icon: const Icon(Icons.check),
              label: const Text('Mark as paid'),
            ),
            if (due.allowPartial) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: () => showPaymentSheet(context, dueId: id),
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Record part payment'),
              ),
            ],
          ],
          const SectionHeader('Payment history'),
          if (payments.isEmpty) Text('No payments yet.', style: TextStyle(color: c.onSurfaceVariant)),
          for (final p in payments)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.check_circle, color: Colors.green.shade600),
              title: Text(money(p.amount)),
              subtitle: Text(shortDate(p.paidOn)),
              trailing: IconButton(
                tooltip: 'Undo payment',
                icon: const Icon(Icons.undo),
                onPressed: () => ref.read(ledgerProvider.notifier).deletePayment(p.id),
              ),
            ),
        ]),
      );
    });
  }
}
