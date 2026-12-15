import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../sheets/people_money.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

const _green = Color(0xFF22A06B);
const _orange = Color(0xFFE8890C);

double? _amount(String s) => double.tryParse(s.replaceAll(RegExp(r'[^0-9.]'), ''));

void _undo(BuildContext context, String text, VoidCallback undo) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        persist: false,
        action: SnackBarAction(label: 'Undo', onPressed: undo),
      ),
    );
}

// ================================================================ Lent & owed

/// Money between you and family or friends: who owes whom, settled in a tap.
class PeopleScreen extends ConsumerWidget {
  const PeopleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debts = ref.watch(debtsProvider);
    final b = balances(debts);
    final owedToMe = b.values.where((v) => v > 0).fold(0.0, (t, v) => t + v);
    final iOwe = b.values.where((v) => v < 0).fold(0.0, (t, v) => t - v);
    final people = b.keys.toList()..sort((x, y) => b[y]!.abs().compareTo(b[x]!.abs()));
    return Scaffold(
      appBar: AppBar(title: const Text('Lent & owed')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => addDebt(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: debts.isEmpty
          ? const EmptyState(
              icon: Icons.handshake_outlined,
              title: 'Nobody owes anybody',
              message: 'Lent ₹2,000 to a friend, or borrowed from family? Add it so you never forget who owes whom.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        Expanded(child: _Total('People owe you', owedToMe, _green)),
                        Expanded(child: _Total('You owe', iOwe, _orange)),
                      ],
                    ),
                  ),
                ),
                for (final (i, p) in people.indexed)
                  FadeSlideIn(
                    index: i + 1,
                    child: _PersonCard(person: p, balance: b[p]!, debts: debts.where((d) => d.person == p).toList()),
                  ),
              ],
            ),
    );
  }
}

class _Total extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  const _Total(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
      Text(
        money(value),
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: value > 0 ? color : null,
          fontFeatures: tabular,
        ),
      ),
    ],
  );
}

class _PersonCard extends ConsumerWidget {
  final String person;
  final double balance;
  final List<Debt> debts;
  const _PersonCard({required this.person, required this.balance, required this.debts});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final theyOwe = balance > 0;
    final color = theyOwe ? _green : _orange;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: .15),
                  child: Text(person.isEmpty ? '?' : person[0].toUpperCase(), style: TextStyle(color: color)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(person, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      Text(theyOwe ? 'owes you' : 'you owe', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                    ],
                  ),
                ),
                Text(
                  money(balance.abs()),
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: color, fontFeatures: tabular),
                ),
                const SizedBox(width: 4),
                TextButton(
                  onPressed: () async {
                    final all = [...debts];
                    for (final d in all) {
                      await ref.read(debtsProvider.notifier).remove(d.id);
                    }
                    if (context.mounted) {
                      _undo(context, 'Settled with $person', () async {
                        for (final d in all) {
                          await ref.read(debtsProvider.notifier).restore(d);
                        }
                      });
                    }
                  },
                  child: const Text('Settle'),
                ),
              ],
            ),
            for (final d in debts)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.only(left: 52, right: 8),
                title: Text(
                  '${d.theyOwe ? 'Lent' : 'Borrowed'} ${money(d.amount)}${d.note.isEmpty ? '' : ' · ${d.note}'}',
                ),
                subtitle: Text(DateFormat('d MMM yyyy').format(d.date)),
                trailing: const Icon(Icons.more_horiz_rounded, size: 18),
                onTap: () => _debtActions(context, ref, d),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> _debtActions(BuildContext context, WidgetRef ref, Debt d) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (c) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const Icon(Icons.price_check_rounded),
          title: Text(d.theyOwe ? 'Got some of it back' : 'Paid some of it back'),
          onTap: () async {
            Navigator.pop(c);
            final ctrl = TextEditingController();
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: Text(d.theyOwe ? 'How much came back?' : 'How much did you pay?'),
                content: TextField(
                  controller: ctrl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(prefixText: '₹ ', hintText: '${d.amount.round()}'),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                  TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
                ],
              ),
            );
            final v = _amount(ctrl.text);
            if (ok == true && v != null && v > 0) await ref.read(debtsProvider.notifier).reduce(d.id, v);
          },
        ),
        ListTile(
          leading: const Icon(Icons.delete_outline_rounded),
          title: const Text('Delete'),
          onTap: () {
            Navigator.pop(c);
            ref.read(debtsProvider.notifier).remove(d.id);
            _undo(context, 'Deleted', () => ref.read(debtsProvider.notifier).restore(d));
          },
        ),
      ],
    ),
  ),
);

/// Add money you lent or borrowed.
Future<void> addDebt(BuildContext context, WidgetRef ref) async {
  final people = {for (final d in ref.read(debtsProvider)) d.person}.toList();
  final name = TextEditingController();
  final amount = TextEditingController();
  final note = TextEditingController();
  var theyOwe = true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Lent or borrowed'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('I lent')),
                  ButtonSegment(value: false, label: Text('I borrowed')),
                ],
                selected: {theyOwe},
                onSelectionChanged: (v) => set(() => theyOwe = v.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: name,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: theyOwe ? 'To whom' : 'From whom', hintText: 'Rahul'),
              ),
              if (people.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final p in people.take(6))
                      ActionChip(label: Text(p), onPressed: () => set(() => name.text = p)),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ ', hintText: '2000'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'Note (optional)', hintText: 'Dinner, rent share…'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
        ],
      ),
    ),
  );
  final v = _amount(amount.text);
  if (ok != true || v == null || v <= 0 || name.text.trim().isEmpty) return;
  await ref.read(debtsProvider.notifier).add(person: name.text, amount: v, theyOwe: theyOwe, note: note.text);
}

/// Home: who owes whom, in one line.
class PeopleHomeCard extends ConsumerWidget {
  const PeopleHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final b = balances(ref.watch(debtsProvider));
    final owed = b.values.where((v) => v > 0).fold(0.0, (t, v) => t + v);
    final owe = b.values.where((v) => v < 0).fold(0.0, (t, v) => t - v);
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        leading: CircleAvatar(
          backgroundColor: c.secondaryContainer,
          child: Icon(Icons.handshake_rounded, color: c.onSecondaryContainer),
        ),
        title: const Text('Lent & owed', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          b.isEmpty
              ? 'Keep track of money with friends and family'
              : [if (owed > 0) '${money(owed)} owed to you', if (owe > 0) 'you owe ${money(owe)}'].join(' · '),
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => context.push('/people'),
      ),
    );
  }
}

// ============================================================= Subscriptions

/// Things that renew by themselves: what's next and what they cost.
class SubscriptionsScreen extends ConsumerWidget {
  const SubscriptionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final subs = [...ref.watch(subsProvider)]..sort((a, b) => nextCharge(a, now).compareTo(nextCharge(b, now)));
    final total = monthlyCost(subs);
    return Scaffold(
      appBar: AppBar(title: const Text('Subscriptions')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => editSub(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: subs.isEmpty
          ? const EmptyState(
              icon: Icons.autorenew_rounded,
              title: 'No subscriptions yet',
              message:
                  'Add Netflix, your phone recharge, gym fees… You\'ll get a reminder the day before each one renews.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Every month', style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
                        Text(
                          money(total),
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, fontFeatures: tabular),
                        ),
                        Text(
                          '${money(total * 12)} a year · ${subs.length} subscription${subs.length == 1 ? '' : 's'}',
                          style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                for (final (i, s) in subs.indexed)
                  FadeSlideIn(
                    index: i + 1,
                    child: Card(
                      margin: const EdgeInsets.only(top: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: c.primaryContainer,
                          child: Text(s.name.isEmpty ? '?' : s.name[0].toUpperCase()),
                        ),
                        title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(_renews(s, now)),
                        trailing: Text(
                          '${money(s.amount)}${s.month == null ? '/mo' : '/yr'}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabular),
                        ),
                        onTap: () => editSub(context, ref, s),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

String _renews(Sub s, DateTime now) {
  final next = nextCharge(s, now);
  final days = next.difference(DateTime(now.year, now.month, now.day)).inDays;
  final when = days == 0
      ? 'today'
      : days == 1
      ? 'tomorrow'
      : 'in $days days';
  return 'Renews $when · ${DateFormat('d MMM').format(next)}';
}

/// Add or change a subscription; [s] null adds a new one.
Future<void> editSub(BuildContext context, WidgetRef ref, [Sub? s]) async {
  final name = TextEditingController(text: s?.name ?? '');
  final amount = TextEditingController(text: s == null ? '' : s.amount.round().toString());
  final day = TextEditingController(text: '${s?.day ?? DateTime.now().day}');
  var yearly = s?.month != null;
  var month = s?.month ?? DateTime.now().month;
  final result = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(s == null ? 'New subscription' : s.name),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: name,
                autofocus: s == null,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Name', hintText: 'Netflix'),
              ),
              if (s == null) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final n in const ['Netflix', 'Spotify', 'Phone recharge', 'YouTube', 'Gym', 'Wi-Fi'])
                      ActionChip(label: Text(n), onPressed: () => set(() => name.text = n)),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ ', hintText: '649'),
              ),
              const SizedBox(height: 10),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Monthly')),
                  ButtonSegment(value: true, label: Text('Yearly')),
                ],
                selected: {yearly},
                onSelectionChanged: (v) => set(() => yearly = v.first),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: day,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Renews on day', hintText: '5'),
                    ),
                  ),
                  if (yearly) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: month,
                        decoration: const InputDecoration(labelText: 'Month'),
                        items: [
                          for (var m = 1; m <= 12; m++)
                            DropdownMenuItem(value: m, child: Text(DateFormat('MMM').format(DateTime(2026, m)))),
                        ],
                        onChanged: (v) => set(() => month = v ?? month),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        actions: [
          if (s != null) TextButton(onPressed: () => Navigator.pop(c, 'delete'), child: const Text('Delete')),
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, 'save'), child: const Text('Save')),
        ],
      ),
    ),
  );
  final n = ref.read(subsProvider.notifier);
  if (result == 'delete' && s != null) {
    await n.remove(s.id);
    if (context.mounted) _undo(context, 'Deleted ${s.name}', () => n.restore(s));
    return;
  }
  final v = _amount(amount.text);
  if (result != 'save' || v == null || v <= 0 || name.text.trim().isEmpty) return;
  await n.put(
    id: s?.id,
    name: name.text,
    amount: v,
    day: int.tryParse(day.text.trim()) ?? 1,
    month: yearly ? month : null,
  );
}

/// Home: monthly total and what renews next.
class SubsHomeCard extends ConsumerWidget {
  const SubsHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final subs = [...ref.watch(subsProvider)]..sort((a, b) => nextCharge(a, now).compareTo(nextCharge(b, now)));
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        leading: CircleAvatar(
          backgroundColor: c.tertiaryContainer,
          child: Icon(Icons.autorenew_rounded, color: c.onTertiaryContainer),
        ),
        title: Text(
          subs.isEmpty ? 'Subscriptions' : 'Subscriptions · ${money(monthlyCost(subs))}/mo',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          subs.isEmpty
              ? 'Netflix, recharge, Wi-Fi: get a reminder before each renews'
              : 'Next: ${subs.first.name} ${money(subs.first.amount)}, ${_renews(subs.first, now).split(' · ').first.toLowerCase()}',
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => context.push('/subscriptions'),
      ),
    );
  }
}
