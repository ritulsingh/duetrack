import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => Navigator.pop(c, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// A form field that opens a date picker.
class DateField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        final now = DateTime.now();
        final d = await showDatePicker(
          context: context,
          initialDate: value ?? now,
          firstDate: firstDate ?? DateTime(now.year - 10),
          lastDate: lastDate ?? DateTime(now.year + 30),
        );
        if (d != null) onChanged(d);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today_outlined)),
        child: Text(value == null ? 'Select date' : shortDate(value!)),
      ),
    );
  }
}

Future<void> _sheet(BuildContext context, Widget child) => showModalBottomSheet(
  context: context,
  useRootNavigator: true, // above the floating tab bar
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (c) =>
      Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(c).viewInsets.bottom), child: child),
);

Future<void> showStatementSheet(BuildContext context, {required String accountId}) =>
    _sheet(context, _StatementForm(accountId: accountId));

class _StatementForm extends ConsumerStatefulWidget {
  final String accountId;
  const _StatementForm({required this.accountId});

  @override
  ConsumerState<_StatementForm> createState() => _StatementFormState();
}

class _StatementFormState extends ConsumerState<_StatementForm> {
  final _total = TextEditingController();
  final _min = TextEditingController();
  DateTime _statement = DateTime.now();
  DateTime? _due;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Add statement', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        TextField(
          controller: _total,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Total statement bill (₹)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _min,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Minimum due (₹, optional)'),
        ),
        const SizedBox(height: 12),
        DateField(label: 'Statement date', value: _statement, onChanged: (d) => setState(() => _statement = d)),
        const SizedBox(height: 12),
        DateField(label: 'Due date', value: _due, onChanged: (d) => setState(() => _due = d)),
        const SizedBox(height: 20),
        FilledButton(onPressed: _save, child: const Text('Save statement')),
      ],
    );
  }

  Future<void> _save() async {
    final total = parseAmount(_total.text);
    if (total == null || total == 0 || _due == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter the bill amount and due date.')));
      return;
    }
    try {
      await ref
          .read(ledgerProvider.notifier)
          .addStatement(
            accountId: widget.accountId,
            statementDate: _statement,
            dueDate: _due!,
            totalBill: total,
            minimumDue: parseAmount(_min.text),
          );
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }
}

Future<void> showPaymentSheet(BuildContext context, {required String dueId}) =>
    _sheet(context, _PaymentForm(dueId: dueId));

class _PaymentForm extends ConsumerStatefulWidget {
  final String dueId;
  const _PaymentForm({required this.dueId});

  @override
  ConsumerState<_PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends ConsumerState<_PaymentForm> {
  late final TextEditingController _amount;
  DateTime _date = DateTime.now();

  @override
  void initState() {
    super.initState();
    final ledger = ref.read(ledgerProvider).requireValue;
    final due = ledger.due(widget.dueId)!;
    _amount = TextEditingController(text: ledger.remainingFor(due).toStringAsFixed(0));
  }

  @override
  Widget build(BuildContext context) {
    final ledger = ref.watch(ledgerProvider).requireValue;
    final due = ledger.due(widget.dueId)!;
    final remaining = ledger.remainingFor(due);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Record payment', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          '${money(remaining)} left on ${due.title}',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _amount,
          enabled: due.allowPartial,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Amount paid (₹)',
            helperText: due.allowPartial ? null : 'One-time payment. Partial payments are not allowed.',
          ),
        ),
        if (due.minimumDue != null && due.allowPartial) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ActionChip(
                label: Text('Minimum ${money(due.minimumDue!)}'),
                onPressed: () => _amount.text = due.minimumDue!.toStringAsFixed(0),
              ),
              ActionChip(
                label: Text('Full ${money(remaining)}'),
                onPressed: () => _amount.text = remaining.toStringAsFixed(0),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        DateField(
          label: 'Payment date',
          value: _date,
          lastDate: DateTime.now(),
          onChanged: (d) => setState(() => _date = d),
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: _save, child: const Text('Save payment')),
      ],
    );
  }

  Future<void> _save() async {
    final amount = parseAmount(_amount.text);
    if (amount == null || amount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid rupee amount.')));
      return;
    }
    try {
      await ref.read(ledgerProvider.notifier).recordPayment(dueId: widget.dueId, amount: amount, paidOn: _date);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }
}
