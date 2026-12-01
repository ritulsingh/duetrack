import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import 'sheet_style.dart';

/// Unwraps the ledger's loading / error states once for every screen.
class LedgerView extends ConsumerWidget {
  final Widget Function(BuildContext context, Ledger ledger) builder;
  const LedgerView({super.key, required this.builder});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(ledgerProvider).when(
          data: (l) => builder(context, l),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Could not load your data.\n$e'))),
        );
  }
}

class StatusPill extends StatelessWidget {
  final DueStatus status;
  const StatusPill(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = statusStyle(status, Theme.of(context).colorScheme);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: s.color.withValues(alpha: .12), borderRadius: BorderRadius.circular(99)),
      child: Text(s.label, style: TextStyle(color: s.color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const SectionHeader(this.title, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
        child: Row(children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
          ?trailing,
        ]),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  const EmptyState({super.key, required this.icon, required this.title, this.message});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      child: Column(children: [
        Icon(icon, size: 44, color: c.outline),
        const SizedBox(height: 12),
        Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
        if (message != null) ...[
          const SizedBox(height: 4),
          Text(message!, style: TextStyle(color: c.onSurfaceVariant), textAlign: TextAlign.center),
        ],
      ]),
    );
  }
}

/// Coloured rounded square with the lender's initial, so each loan is easy to
/// tell apart at a glance.
class LenderAvatar extends StatelessWidget {
  final String name;
  final double size;
  const LenderAvatar(this.name, {super.key, this.size = 42});

  @override
  Widget build(BuildContext context) {
    final color = colorFor(name);
    final letter = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color.withValues(alpha: .18), borderRadius: BorderRadius.circular(size * .3)),
      child: Text(letter, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: size * .42)),
    );
  }
}

/// "Today", "Tomorrow", "In 3 days", "2 days late", or a date further out.
String dueWhen(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final days = DateTime(d.year, d.month, d.day).difference(DateTime(n.year, n.month, n.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  if (days == -1) return '1 day late';
  if (days < 0) return '${-days} days late';
  if (days <= 6) return 'In $days days';
  return dayMonth(d);
}

/// Marks what is left on a due as paid today, after a confirmation.
Future<void> quickPay(BuildContext context, WidgetRef ref, Ledger ledger, Due due) async {
  final account = ledger.account(due.accountId);
  final left = ledger.remainingFor(due);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('Mark ${money(left)} as paid?'),
      content: Text('${account?.name ?? ''} · ${due.title}\nRecorded as paid today.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Mark paid'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  await ref.read(ledgerProvider.notifier).markPaid(due.id);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${account?.name ?? 'Payment'}: ${money(left)} marked paid')));
  }
}

/// A due row: lender, what it is, when, and the amount. Overdue and due-soon
/// rows show when they are due in colour; unpaid rows get a quick pay button.
class DueTile extends ConsumerWidget {
  final Ledger ledger;
  final Due due;
  final bool showAccount;
  final bool showPay;
  const DueTile({super.key, required this.ledger, required this.due, this.showAccount = true, this.showPay = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final account = ledger.account(due.accountId);
    final status = ledger.statusOf(due);
    final paid = status == DueStatus.paid;
    final remaining = ledger.remainingFor(due);
    final style = statusStyle(status, c);
    final name = account?.name ?? 'Unknown';
    final whenColor = switch (status) {
      DueStatus.overdue || DueStatus.dueToday => style.color,
      DueStatus.dueSoon => style.color,
      _ => c.onSurfaceVariant,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/due/${due.id}'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Row(children: [
            LenderAvatar(name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(showAccount ? name : due.title,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(
                      text: paid ? 'Paid' : dueWhen(due.dueDate),
                      style: TextStyle(color: paid ? Colors.green.shade600 : whenColor, fontWeight: FontWeight.w600),
                    ),
                    TextSpan(text: showAccount ? ' · ${due.title}' : ' · ${shortDate(due.dueDate)}'),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            Text(
              money(paid ? due.amount : remaining),
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: paid ? c.onSurfaceVariant : null),
            ),
            if (showPay && !paid) ...[
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Mark paid',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.check_circle_outline, color: c.primary),
                onPressed: () => quickPay(context, ref, ledger, due),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

void showError(BuildContext context, Object e) {
  final msg = e is StateError ? e.message : 'Something went wrong. Try again.';
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

double? parseAmount(String s) {
  final v = double.tryParse(s.replaceAll(',', '').trim());
  return v == null || v < 0 ? null : v;
}
