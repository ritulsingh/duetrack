import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../../sheets/google_auth.dart';
import '../../sheets/sheet_cache.dart';
import '../../sheets/sheets_api.dart';
import '../../sheets/spend_log.dart';
import 'motion.dart';

/// Unwraps the ledger's loading / error states once for every screen.
class LedgerView extends ConsumerWidget {
  final Widget Function(BuildContext context, Ledger ledger) builder;
  const LedgerView({super.key, required this.builder});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(ledgerProvider)
        .when(
          data: (l) => builder(context, l),
          loading: () => const SkeletonList(),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Could not load your data.\n${friendlyError(e)}', textAlign: TextAlign.center),
            ),
          ),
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
      child: Text(
        s.label,
        style: TextStyle(color: s.color, fontSize: 12, fontWeight: FontWeight.w600),
      ),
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
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        ),
        ?trailing,
      ],
    ),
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
      child: Column(
        children: [
          Icon(icon, size: 44, color: c.outline),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: 4),
            Text(
              message!,
              style: TextStyle(color: c.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// Coloured rounded square with the lender's initial, so each loan is easy to
/// tell apart at a glance.
class LenderAvatar extends StatelessWidget {
  final String name;
  final double size;

  /// Set to make the badge fly between screens (needs to be unique per screen).
  final Object? heroTag;
  const LenderAvatar(this.name, {super.key, this.size = 42, this.heroTag});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final letter = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    final badge = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.surfaceContainerHigh, shape: BoxShape.circle),
      child: Text(
        letter,
        style: TextStyle(
          color: c.onSurface,
          fontWeight: FontWeight.w700,
          fontSize: size * .4,
          decoration: TextDecoration.none,
        ),
      ),
    );
    return heroTag == null ? badge : Hero(tag: heroTag!, child: badge);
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
  final canLog = ref.read(googleAuthProvider).signedIn && hasSpendLog(ref);
  var logIt = canLog && await EmiLogPref.get();
  if (!context.mounted) return;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        final cs = Theme.of(c).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    LenderAvatar(account?.name ?? '?', size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            account?.name ?? 'Payment',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                          Text(due.title, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                        ],
                      ),
                    ),
                    Text(
                      money(left),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20, fontFeatures: tabular),
                    ),
                  ],
                ),
                if (canLog) ...[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Also add to my spending sheet'),
                    value: logIt,
                    onChanged: (v) => set(() => logIt = v),
                  ),
                ] else
                  const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(c, true),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Mark as paid today'),
                ),
                const SizedBox(height: 4),
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (ok != true) return;
  if (canLog) await EmiLogPref.set(logIt);
  await ref.read(ledgerProvider.notifier).markPaid(due.id);
  if (!context.mounted) return;
  showPaidBurst(context, '${money(left)} paid · ${account?.name ?? ''}');
  if (logIt) {
    final r = await _logEmi(context, ref, account, left);
    if (r != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Added to ${r.target.tab.title}')));
    }
  }
}

/// Adds an EMI payment to the spending log. Returns what was written, or
/// null (with a message) when there is no log or the write failed.
Future<({LogTarget target, int row, List<int> columns})?> _logEmi(
  BuildContext context,
  WidgetRef ref,
  Account? account,
  double amount,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final target = await findSpendLog(ref);
    if (target == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No spending log found in your sheets, so it was not added there.')),
      );
      return null;
    }
    final w = await addExpense(
      ref,
      target,
      amount: amount,
      description: '${account?.name ?? 'Loan'} EMI',
      category: 'EMI',
    );
    return (target: target, row: w.row, columns: w.columns);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Paid, but could not add it to your sheet. ${friendlyError(e)}')));
    return null;
  }
}

/// Marks a due paid straight away (used by swipe), with an Undo that also
/// removes the row it added to the spending sheet.
Future<void> swipePay(BuildContext context, WidgetRef ref, Ledger ledger, Due due) async {
  final account = ledger.account(due.accountId);
  final left = ledger.remainingFor(due);
  final before = {for (final p in ledger.payments) p.id};
  final store = ref.read(ledgerProvider.notifier);
  final container = ProviderScope.containerOf(context, listen: false);
  await store.markPaid(due.id);
  if (!context.mounted) return;
  showPaidBurst(context, '${money(left)} paid · ${account?.name ?? ''}');
  final added =
      ref.read(ledgerProvider).value?.payments.where((p) => !before.contains(p.id)).map((p) => p.id).toList() ??
      const [];
  final logged = ref.read(googleAuthProvider).signedIn && hasSpendLog(ref) && await EmiLogPref.get() && context.mounted
      ? await _logEmi(context, ref, account, left)
      : null;
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          '${account?.name ?? 'Payment'} marked paid${logged == null ? '' : ' · added to ${logged.target.tab.title}'}',
        ),
        duration: const Duration(seconds: 6),
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            for (final id in added) {
              await store.deletePayment(id);
            }
            if (logged != null) await clearCells(container, logged.target, logged.row, logged.columns);
          },
        ),
      ),
    );
}

/// A due row: lender, what it is, when, and the amount. Overdue and due-soon
/// rows show when they are due in colour; unpaid rows get a quick pay button.
class DueTile extends ConsumerWidget {
  final Ledger ledger;
  final Due due;
  final bool showAccount;
  final bool showPay;

  /// Position in its list, to stagger the entrance animation.
  final int index;

  /// A plain row for use inside a [GroupCard], instead of its own card.
  final bool flat;
  const DueTile({
    super.key,
    required this.ledger,
    required this.due,
    this.showAccount = true,
    this.showPay = false,
    this.index = 0,
    this.flat = false,
  });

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
    final row = InkWell(
      borderRadius: flat ? null : BorderRadius.circular(20),
      onTap: () => context.push('/due/${due.id}'),
      child: Padding(
        padding: flat ? const EdgeInsets.fromLTRB(16, 12, 16, 12) : const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Row(
          children: [
            LenderAvatar(name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    showAccount ? name : due.title,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: paid ? 'Paid' : dueWhen(due.dueDate),
                          style: TextStyle(
                            color: paid ? Colors.green.shade600 : whenColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(text: showAccount ? ' · ${due.title}' : ' · ${shortDate(due.dueDate)}'),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (paid)
              const PaidMark()
            else
              Text(money(remaining), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            if (showPay && !paid && !flat) ...[
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Mark paid',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.check_circle_outline, color: c.primary),
                onPressed: () => quickPay(context, ref, ledger, due),
              ),
            ],
          ],
        ),
      ),
    );
    final card = flat
        ? row
        : Pressable(
            child: Card(margin: const EdgeInsets.only(bottom: 8), child: row),
          );
    if (!showPay || paid) return FadeSlideIn(index: index, child: card);
    // Swipe right to mark paid; the row stays and updates in place.
    return FadeSlideIn(
      index: index,
      child: Dismissible(
        key: ValueKey('pay-${due.id}'),
        direction: DismissDirection.startToEnd,
        dismissThresholds: const {DismissDirection.startToEnd: .35},
        confirmDismiss: (_) async {
          await swipePay(context, ref, ledger, due);
          return false;
        },
        background: Container(
          margin: flat ? EdgeInsets.zero : const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: const Color(0xFF22A06B),
            borderRadius: flat ? null : BorderRadius.circular(20),
          ),
          child: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Colors.white),
              SizedBox(width: 10),
              Text(
                'Mark paid',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        child: card,
      ),
    );
  }
}

/// Rows sharing one card, separated by thin lines (like phone settings).
class GroupCard extends StatelessWidget {
  final List<Widget> children;
  final double indent;
  const GroupCard({super.key, required this.children, this.indent = 70});

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0)
            Divider(
              height: 1,
              indent: indent,
              color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: .6),
            ),
          children[i],
        ],
      ],
    ),
  );
}

/// Turns any error into a short sentence a person can act on.
String friendlyError(Object e) {
  if (isNetworkError(e)) return "You're offline. Check your internet and try again.";
  if (e is SheetsException) return e.message;
  if (e is StateError) return e.message;
  debugPrint('Unexpected error: $e');
  return 'Something went wrong. Try again.';
}

void showError(BuildContext context, Object e) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
}

/// A full-screen problem with a Try again button.
class ErrorState extends StatelessWidget {
  final String title;
  final Object error;
  final VoidCallback? onRetry;
  final IconData icon;
  const ErrorState({
    super.key,
    required this.title,
    required this.error,
    this.onRetry,
    this.icon = Icons.cloud_off_rounded,
  });

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      EmptyState(icon: icon, title: title, message: friendlyError(error)),
      if (onRetry != null)
        OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Try again'),
        ),
    ],
  );
}

double? parseAmount(String s) {
  final v = double.tryParse(s.replaceAll(',', '').trim());
  return v == null || v < 0 ? null : v;
}

/// Shown in place of the amount once a payment is done.
class PaidMark extends StatelessWidget {
  const PaidMark({super.key});

  @override
  Widget build(BuildContext context) {
    final green = Colors.green.shade600;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: green.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_rounded, size: 16, color: green),
          const SizedBox(width: 4),
          Text('Paid', style: TextStyle(color: green, fontWeight: FontWeight.w700, fontSize: 13)),
        ],
      ),
    );
  }
}
