import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/sheet_style.dart';
import 'sheets.dart';

/// All loans and cards, most money left first.
class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  String _query = '';
  AccountType? _type;
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Loans & cards')),
      floatingActionButtonLocation: const AboveBarFab(),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        tooltip: 'Add loan or card',
        onPressed: () => context.push('/entry'),
        child: const Icon(Icons.add),
      ),
      body: LedgerView(
        builder: (context, ledger) {
          bool done(Account a) => ledger.duesFor(a.id).isNotEmpty && ledger.outstandingFor(a.id) < .01;
          final all = ledger.accounts.where((a) => _type == null || a.type == _type).toList();
          final active = all.where((a) => !done(a)).toList();
          final finished = all.where(done).toList();
          final q = _query.toLowerCase();
          List<Account> filter(List<Account> l) =>
              l.where((a) => a.name.toLowerCase().contains(q)).toList()
                ..sort((a, b) => ledger.outstandingFor(b.id).compareTo(ledger.outstandingFor(a.id)));
          final monthly = active.fold(0.0, (s, a) => s + (a.emi ?? 0));
          final left = active.fold(0.0, (s, a) => s + ledger.outstandingFor(a.id));
          final types = {for (final a in ledger.accounts) a.type};

          if (ledger.accounts.isEmpty) {
            return const EmptyState(
              icon: Icons.account_balance_outlined,
              title: 'No loans or cards yet',
              message: 'Tap + to add one, or import your loans from a sheet in Settings.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 170),
            children: [
              Text(
                '${active.length} active · ${money(monthly.roundToDouble())}/month · ${money(left.roundToDouble())} left',
                style: TextStyle(color: c.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              if (_type == null && _query.isEmpty && active.length > 1) ...[
                FadeSlideIn(child: Card(child: Padding(padding: const EdgeInsets.all(16), child: OwedDonut(ledger: ledger)))),
                const SizedBox(height: 10),
                FadeSlideIn(index: 1, child: Card(child: Padding(padding: const EdgeInsets.all(16), child: PayoffTimeline(ledger: ledger)))),
                const SectionHeader('All loans'),
              ],
              if (ledger.accounts.length > 8)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    decoration: const InputDecoration(hintText: 'Search', prefixIcon: Icon(Icons.search), isDense: true),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
              if (types.length > 1)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [_chip('All', null), for (final t in AccountType.values.where(types.contains)) _chip(t.label, t)],
                  ),
                ),
              for (final (i, a) in filter(active).indexed)
                FadeSlideIn(
                  index: i,
                  child: Pressable(
                    child: _AccountRow(ledger: ledger, account: a),
                  ),
                ),
              if (finished.isNotEmpty) ...[
                TextButton.icon(
                  onPressed: () => setState(() => _showDone = !_showDone),
                  icon: Icon(_showDone ? Icons.expand_less : Icons.expand_more),
                  label: Text('${_showDone ? 'Hide' : 'Show'} ${finished.length} paid off'),
                ),
                if (_showDone)
                  for (final a in filter(finished)) _AccountRow(ledger: ledger, account: a),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _chip(String label, AccountType? t) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      showCheckmark: false,
      selected: _type == t,
      onSelected: (_) => setState(() => _type = t),
    ),
  );
}

class _AccountRow extends StatelessWidget {
  final Ledger ledger;
  final Account account;
  const _AccountRow({required this.ledger, required this.account});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dues = ledger.duesFor(account.id).where((d) => d.title != 'Paid before DueTrack').toList();
    final paidCount = dues.where(ledger.isPaid).length;
    final next = dues.where((d) => !ledger.isPaid(d)).firstOrNull;
    final left = ledger.outstandingFor(account.id);
    final overdue = next != null && ledger.statusOf(next) == DueStatus.overdue;
    // "in 3 days", "today", "2 days late", or a date like "10 Dec".
    String when(DateTime d) {
      final w = dueWhen(d);
      return w == dayMonth(d) ? w : w.toLowerCase();
    }

    final detail = switch (account.type) {
      AccountType.creditCard => next == null ? 'No bill due' : 'Bill due ${when(next.dueDate)}',
      _ when next == null => 'Paid off',
      _ => '$paidCount of ${dues.length} paid · next ${when(next.dueDate)}',
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/account/${account.id}'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
          child: Column(
            children: [
              Row(
                children: [
                  LenderAvatar(account.name, heroTag: 'lender-${account.id}'),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.name,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: overdue ? c.error : c.onSurfaceVariant,
                            fontSize: 13,
                            fontWeight: overdue ? FontWeight.w600 : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(money(left.roundToDouble()), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Text('left', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                    ],
                  ),
                ],
              ),
              if (account.type != AccountType.creditCard && dues.length > 1) ...[
                const SizedBox(height: 10),
                AnimatedBar(value: paidCount / dues.length, height: 5, color: colorFor(account.name)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One loan or card: how much is left, the next payment, the facts, and the
/// schedule.
class AccountDetailScreen extends ConsumerStatefulWidget {
  final String id;
  const AccountDetailScreen({super.key, required this.id});

  @override
  ConsumerState<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends ConsumerState<AccountDetailScreen> {
  bool _showPaid = false;

  @override
  Widget build(BuildContext context) {
    final id = widget.id;
    return LedgerView(
      builder: (context, ledger) {
        final account = ledger.account(id);
        if (account == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(icon: Icons.error_outline, title: 'This loan was deleted.'),
          );
        }
        final c = Theme.of(context).colorScheme;
        final dues = ledger.duesFor(id);
        final schedule = dues.where((d) => d.title != 'Paid before DueTrack').toList();
        final paidDues = schedule.where(ledger.isPaid).toList();
        final openDues = schedule.where((d) => !ledger.isPaid(d)).toList();
        final paidTotal = ledger.paymentsFor(id).fold(0.0, (s, p) => s + p.amount);
        final left = ledger.outstandingFor(id);
        final total = paidTotal + left;
        final next = openDues.firstOrNull;
        final isCard = account.type == AccountType.creditCard;
        final color = colorFor(account.name);

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                LenderAvatar(account.name, size: 34, heroTag: 'lender-${account.id}'),
                const SizedBox(width: 10),
                Expanded(child: Text(account.name, overflow: TextOverflow.ellipsis)),
              ],
            ),
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'delete') {
                    final ok = await confirm(
                      context,
                      title: 'Delete ${account.name}?',
                      message: 'Its schedule and payment history will be deleted too.',
                      action: 'Delete',
                    );
                    if (ok && context.mounted) {
                      context.pop();
                      await ref.read(ledgerProvider.notifier).deleteAccount(id);
                    }
                  } else if (v == 'statement') {
                    showStatementSheet(context, accountId: id);
                  }
                },
                itemBuilder: (_) => [
                  if (isCard)
                    const PopupMenuItem(
                      value: 'statement',
                      child: ListTile(leading: Icon(Icons.post_add), title: Text('Add statement')),
                    ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Delete')),
                  ),
                ],
              ),
            ],
          ),
          floatingActionButton: isCard
              ? FloatingActionButton.extended(
                  heroTag: null,
                  onPressed: () => showStatementSheet(context, accountId: id),
                  icon: const Icon(Icons.post_add),
                  label: const Text('Add statement'),
                )
              : null,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 170),
            children: [
              // How much is left
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(children: [
                    ProgressRing(
                      value: total == 0 ? 0 : paidTotal / total,
                      size: 96,
                      stroke: 10,
                      color: color,
                      track: c.surfaceContainerHighest,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('${total == 0 ? 0 : (paidTotal / total * 100).round()}%',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
                        Text('paid', style: TextStyle(color: c.onSurfaceVariant, fontSize: 11)),
                      ]),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(isCard ? 'Bills left to pay' : 'Left to pay', style: TextStyle(color: c.onSurfaceVariant)),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: CountUp(
                            value: left.roundToDouble(),
                            format: (v) => money(v.roundToDouble()),
                            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -1),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            '${money(paidTotal.roundToDouble())} paid',
                            if (!isCard && schedule.isNotEmpty) '${paidDues.length} of ${schedule.length} EMIs',
                          ].join(' · '),
                          style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                        ),
                        if (!isCard && openDues.isNotEmpty)
                          Text('Ends ${shortDate(openDues.last.dueDate)}',
                              style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13)),
                      ]),
                    ),
                  ]),
                ),
              ),

              // Next payment
              if (next != null) ...[
                const SectionHeader('Next payment'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(next.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                                  Text(
                                    dueWhen(next.dueDate) == dayMonth(next.dueDate)
                                        ? shortDate(next.dueDate)
                                        : '${shortDate(next.dueDate)} · ${dueWhen(next.dueDate)}',
                                    style: TextStyle(
                                      color: ledger.statusOf(next) == DueStatus.overdue ? c.error : c.onSurfaceVariant,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              money(ledger.remainingFor(next)),
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.tonalIcon(
                                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                                onPressed: () => quickPay(context, ref, ledger, next),
                                icon: const Icon(Icons.check),
                                label: const Text('Mark paid'),
                              ),
                            ),
                            if (next.allowPartial) ...[
                              const SizedBox(width: 8),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                                onPressed: () => showPaymentSheet(context, dueId: next.id),
                                child: const Text('Part pay'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              if (!isCard && schedule.length >= 3) ...[
                const SectionHeader('Balance over time'),
                Card(child: Padding(padding: const EdgeInsets.fromLTRB(8, 18, 18, 10), child: BalanceChart(ledger: ledger, account: account))),
              ],

              // Facts
              if (!isCard) ...[
                const SectionHeader('Loan details'),
                Card(
                  child: Column(
                    children: [
                      if (account.emi != null) _fact(context, 'Monthly EMI', money(account.emi!)),
                      if (account.principal != null)
                        _fact(
                          context,
                          account.type == AccountType.shortTerm ? 'To repay' : 'Loan amount',
                          money(account.principal!),
                        ),
                      if (account.processingFee != null) _fact(context, 'Processing fee', money(account.processingFee!)),
                      if (account.receivedInBank != null) _fact(context, 'Received in bank', money(account.receivedInBank!)),
                      if (account.annualRate != null)
                        _fact(context, 'Interest rate', '${account.annualRate!.toStringAsFixed(2)}% a year'),
                      if (account.type == AccountType.loan && account.principal != null && dues.isNotEmpty)
                        _fact(
                          context,
                          'Total interest + fees',
                          money(dues.fold(0.0, (s, d) => s + d.amount) - account.principal! + (account.processingFee ?? 0)),
                          last: true,
                        ),
                    ],
                  ),
                ),
              ],

              // Schedule
              SectionHeader(
                isCard ? 'Statements' : 'Upcoming EMIs',
                trailing: paidDues.isEmpty
                    ? null
                    : TextButton(
                        onPressed: () => setState(() => _showPaid = !_showPaid),
                        child: Text(_showPaid ? 'Hide paid' : 'Show paid (${paidDues.length})'),
                      ),
              ),
              if (openDues.isEmpty && !_showPaid)
                Text(
                  isCard ? 'No bills due. Add this month\'s statement.' : 'All EMIs are paid.',
                  style: TextStyle(color: c.onSurfaceVariant),
                ),
              Card(
                child: Column(
                  children: [
                    for (final d in [if (_showPaid) ...paidDues, ...openDues.skip(next == null ? 0 : 1)])
                      _ScheduleRow(ledger: ledger, due: d),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _fact(BuildContext context, String k, String v, {bool last = false}) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: c.outlineVariant.withValues(alpha: .4))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(k, style: TextStyle(color: c.onSurfaceVariant)),
          ),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  final Ledger ledger;
  final Due due;
  const _ScheduleRow({required this.ledger, required this.due});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final status = ledger.statusOf(due);
    final paid = status == DueStatus.paid;
    final s = statusStyle(status, c);
    return InkWell(
      onTap: () => context.push('/due/${due.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(
              paid ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 20,
              color: paid ? Colors.green.shade600 : s.color,
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 96,
              child: Text(
                shortDate(due.dueDate),
                style: TextStyle(color: paid ? c.onSurfaceVariant : null, fontWeight: FontWeight.w500),
              ),
            ),
            Expanded(
              child: Text(due.title, style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
            ),
            Text(
              money(paid ? due.amount : ledger.remainingFor(due)),
              style: TextStyle(fontWeight: FontWeight.w600, color: paid ? c.onSurfaceVariant : null),
            ),
          ],
        ),
      ),
    );
  }
}
