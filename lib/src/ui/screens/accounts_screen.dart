import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../../data/prepay.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/profile_button.dart';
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Loans'),
        actions: [
          IconButton(
            tooltip: 'Calendar',
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () => context.push('/calendar'),
          ),
          const ProfileButton(),
        ],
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
              FadeSlideIn(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        _stat(context, 'Left on all loans', money(left.roundToDouble()), 'incl. future interest'),
                        _stat(context, 'Every month', money(monthly.roundToDouble()), '${active.length} active'),
                        _stat(context, 'Set aside', money(ledger.reserve), 'in Profile'),
                      ],
                    ),
                  ),
                ),
              ),
              if (_type == null && _query.isEmpty && active.length > 1) ...[
                const SectionHeader('Who you owe'),
                FadeSlideIn(
                  index: 1,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: OwedDonut(ledger: ledger),
                    ),
                  ),
                ),
                const SectionHeader('When they end'),
                FadeSlideIn(
                  index: 2,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: PayoffTimeline(ledger: ledger),
                    ),
                  ),
                ),
                const SectionHeader('EMIs over the next year'),
                FadeSlideIn(
                  index: 3,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: MonthlyOutgoChart(ledger: ledger),
                    ),
                  ),
                ),
              ],
              const SectionHeader('All loans'),
              if (ledger.accounts.length > 8)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
              if (types.length > 1)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      _chip('All', null),
                      for (final t in AccountType.values.where(types.contains)) _chip(t.label, t),
                    ],
                  ),
                ),
              GroupCard(
                indent: 66,
                children: [for (final a in filter(active)) _AccountRow(ledger: ledger, account: a)],
              ),
              if (finished.isNotEmpty) ...[
                TextButton.icon(
                  onPressed: () => setState(() => _showDone = !_showDone),
                  icon: Icon(_showDone ? Icons.expand_less : Icons.expand_more),
                  label: Text('${_showDone ? 'Hide' : 'Show'} ${finished.length} paid off'),
                ),
                if (_showDone)
                  GroupCard(
                    indent: 66,
                    children: [for (final a in filter(finished)) _AccountRow(ledger: ledger, account: a)],
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _stat(BuildContext context, String label, String value, String hint) {
    final c = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17, fontFeatures: tabular),
            ),
          ),
          Text(hint, style: TextStyle(color: c.onSurfaceVariant, fontSize: 11)),
        ],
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
      margin: EdgeInsets.zero,
      color: Colors.transparent,
      elevation: 0,
      child: InkWell(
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
                      Text(
                        money(left.roundToDouble()),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                      Text('left', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                    ],
                  ),
                ],
              ),
              if (account.type != AccountType.creditCard && dues.length > 1) ...[
                const SizedBox(height: 10),
                AnimatedBar(
                  value: ledger.paidShareFor(account.id),
                  height: 5,
                  color: lenderColors(ledger)[account.id] ?? colorFor(account.name),
                ),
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
                  child: Row(
                    children: [
                      ProgressRing(
                        value: total == 0 ? 0 : paidTotal / total,
                        size: 96,
                        stroke: 10,
                        color: color,
                        track: c.surfaceContainerHighest,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${total == 0 ? 0 : (paidTotal / total * 100).round()}%',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
                            ),
                            Text('paid', style: TextStyle(color: c.onSurfaceVariant, fontSize: 11)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isCard ? 'Bills left to pay' : 'Left to pay',
                              style: TextStyle(color: c.onSurfaceVariant),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: CountUp(
                                value: left.roundToDouble(),
                                format: (v) => money(v.roundToDouble()),
                                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -1),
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
                              Text(
                                'Ends ${shortDate(openDues.last.dueDate)}',
                                style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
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
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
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
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 18, 18, 10),
                    child: BalanceChart(ledger: ledger, account: account),
                  ),
                ),
              ],

              if (!isCard && openDues.length >= 2 && (account.emi ?? 0) > 0) ...[
                const SectionHeader('What if I pay extra?'),
                _PayExtra(account: account, total: schedule.length, open: openDues),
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
                      if (account.processingFee != null)
                        _fact(context, 'Processing fee', money(account.processingFee!)),
                      if (account.receivedInBank != null)
                        _fact(context, 'Received in bank', money(account.receivedInBank!)),
                      if (account.annualRate != null)
                        _fact(context, 'Interest rate', '${account.annualRate!.toStringAsFixed(2)}% a year'),
                      if (account.type == AccountType.loan && account.principal != null && dues.isNotEmpty)
                        _fact(
                          context,
                          'Total interest + fees',
                          money(
                            dues.fold(0.0, (s, d) => s + d.amount) - account.principal! + (account.processingFee ?? 0),
                          ),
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
              if (ledger.paymentsFor(id).isNotEmpty) ...[
                const SectionHeader('Payment history'),
                _PaymentHistory(ledger: ledger, accountId: id),
              ],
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
            if (paid)
              const PaidMark()
            else
              Text(money(ledger.remainingFor(due)), style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

/// Try an extra payment and see how much sooner the loan ends and how much
/// interest it saves, if the lender keeps the EMI and shortens the loan.
class _PayExtra extends StatefulWidget {
  final Account account;
  final int total;
  final List<Due> open;
  const _PayExtra({required this.account, required this.total, required this.open});

  @override
  State<_PayExtra> createState() => _PayExtraState();
}

class _PayExtraState extends State<_PayExtra> {
  double _extra = 0;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final a = widget.account;
    final emi = a.emi!;
    final remaining = widget.open.length;
    final r = monthlyRate(annualRate: a.annualRate, principal: a.principal, emi: emi, count: widget.total);
    final balance = balanceOf(emi: emi, remaining: remaining, r: r);
    // Slider steps of one EMI, up to what's needed to close the loan.
    final steps = (balance / emi).floor().clamp(1, 60);
    final max = (steps * emi).clamp(emi, balance);
    final extra = _extra.clamp(0.0, max);
    final res = prepay(emi: emi, remaining: remaining, r: r, extra: extra);
    final first = widget.open.first.dueDate;
    final oldEnd = widget.open.last.dueDate;
    final newEnd = DateTime(first.year, first.month + res.monthsLeft - 1, first.day);
    final fmt = DateFormat("MMM ''yy");
    final closes = res.monthsLeft == 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Pay extra now', style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
                ),
                Text(
                  money(extra.roundToDouble()),
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, fontFeatures: tabular),
                ),
              ],
            ),
            Slider(
              value: extra,
              max: max,
              divisions: steps,
              padding: const EdgeInsets.symmetric(vertical: 8),
              onChanged: (v) => setState(() => _extra = v),
            ),
            if (extra == 0)
              Text(
                'Slide to see how much sooner ${a.name} ends.',
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
              )
            else ...[
              Row(
                children: [
                  _result(
                    context,
                    closes ? 'Loan closes' : 'Ends',
                    closes ? 'Now' : fmt.format(newEnd),
                    closes ? 'instead of ${fmt.format(oldEnd)}' : '${res.monthsSaved} months sooner',
                  ),
                  _result(
                    context,
                    'Interest saved',
                    r == 0 ? '—' : money(res.interestSaved.roundToDouble()),
                    r == 0 ? 'no interest rate set' : 'about',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Total left now ${money(balance.roundToDouble())}. Check with ${a.name} first, as some lenders charge for paying early.',
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _result(BuildContext context, String label, String value, String hint) {
    final c = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: Color(0xFF22A06B)),
          ),
          Text(hint, style: TextStyle(color: c.onSurfaceVariant, fontSize: 11)),
        ],
      ),
    );
  }
}

/// Payments made on this loan, newest first. Tap one to fix or delete it.
class _PaymentHistory extends StatefulWidget {
  final Ledger ledger;
  final String accountId;
  const _PaymentHistory({required this.ledger, required this.accountId});

  @override
  State<_PaymentHistory> createState() => _PaymentHistoryState();
}

class _PaymentHistoryState extends State<_PaymentHistory> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final list = widget.ledger.paymentsFor(widget.accountId);
    final shown = _all ? list : list.take(5).toList();
    return Column(
      children: [
        GroupCard(
          children: [
            for (final p in shown)
              ListTile(
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor: c.primaryContainer,
                  child: Icon(Icons.check_rounded, size: 18, color: c.onPrimaryContainer),
                ),
                title: Text(
                  money(p.amount),
                  style: TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabular),
                ),
                subtitle: Text([shortDate(p.paidOn), ?widget.ledger.due(p.dueId)?.title].join(' · ')),
                trailing: Icon(Icons.edit_outlined, size: 18, color: c.onSurfaceVariant),
                onTap: () => editPayment(context, p),
              ),
          ],
        ),
        if (list.length > 5)
          TextButton(
            onPressed: () => setState(() => _all = !_all),
            child: Text(_all ? 'Show less' : 'Show all ${list.length}'),
          ),
      ],
    );
  }
}

/// Bottom sheet to change a payment's amount or day, or delete it.
Future<void> editPayment(BuildContext context, Payment p) => showModalBottomSheet(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  builder: (_) => _PaymentEditor(payment: p),
);

class _PaymentEditor extends ConsumerStatefulWidget {
  final Payment payment;
  const _PaymentEditor({required this.payment});

  @override
  ConsumerState<_PaymentEditor> createState() => _PaymentEditorState();
}

class _PaymentEditorState extends ConsumerState<_PaymentEditor> {
  late final _amount = TextEditingController(
    text: widget.payment.amount == widget.payment.amount.roundToDouble()
        ? widget.payment.amount.round().toString()
        : widget.payment.amount.toStringAsFixed(2),
  );
  late DateTime _date = widget.payment.paidOn;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = double.tryParse(_amount.text.replaceAll(',', '').trim());
    try {
      await ref.read(ledgerProvider.notifier).updatePayment(widget.payment.id, amount: v ?? 0, paidOn: _date);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this payment?'),
        content: Text(
          '${money(widget.payment.amount)} on ${shortDate(widget.payment.paidOn)}. The EMI will show as unpaid again.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(ledgerProvider.notifier).deletePayment(widget.payment.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Edit payment', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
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
              label: Text('Paid on ${shortDate(_date)}'),
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2015),
                  lastDate: DateTime.now(),
                );
                if (d != null) setState(() => _date = d);
              },
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _save, child: const Text('Save')),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: _delete,
              style: TextButton.styleFrom(foregroundColor: c.error),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete payment'),
            ),
          ],
        ),
      ),
    );
  }
}
