import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Add a loan, credit card or short-term loan. Step 1 picks the kind with
/// big cards; step 2 asks only what that kind needs, in plain words, with
/// a live summary of what will be created.
class EntryScreen extends ConsumerStatefulWidget {
  const EntryScreen({super.key});

  @override
  ConsumerState<EntryScreen> createState() => _EntryScreenState();
}

class _EntryScreenState extends ConsumerState<EntryScreen> {
  AccountType? _type;
  String? _categoryId;
  final _name = TextEditingController();
  final _principal = TextEditingController();
  final _emi = TextEditingController();
  final _count = TextEditingController();
  final _rate = TextEditingController();
  final _fee = TextEditingController();
  final _repayment = TextEditingController();
  final _received = TextEditingController();
  DateTime? _date;
  bool _saving = false;
  bool _more = false;

  static final _numbers = FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'));

  @override
  Widget build(BuildContext context) {
    final type = _type;
    return Scaffold(
      appBar: AppBar(
        title: Text(switch (type) {
          null => 'Add new',
          AccountType.loan => 'New EMI loan',
          AccountType.creditCard => 'New credit card',
          AccountType.shortTerm => 'New short-term loan',
        }),
        leading: type == null
            ? null
            : IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => _type = null)),
      ),
      body: type == null ? _picker() : _form(type),
    );
  }

  // ------------------------------------------------------------ step 1

  Widget _picker() {
    Widget option(AccountType t, String title, String sub, Color color) {
      final c = Theme.of(context).colorScheme;
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(() {
            _type = t;
            _date = null;
          }),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(accountIcon(t), color: color, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                      const SizedBox(height: 2),
                      Text(sub, style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: c.onSurfaceVariant),
              ],
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        Text('What do you want to track?', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 16),
        option(AccountType.loan, 'EMI loan', 'Same amount every month, e.g. Navi, Ring, SBI', const Color(0xFF5C6BC0)),
        option(AccountType.creditCard, 'Credit card', 'A new bill each month with a due date', const Color(0xFF26A69A)),
        option(AccountType.shortTerm, 'Short-term loan', 'Paid back in one go on a date', const Color(0xFFEF6C00)),
      ],
    );
  }

  // ------------------------------------------------------------ step 2

  Widget _form(AccountType type) {
    final ledger = ref.watch(ledgerProvider).value;
    final categories = ledger?.categories ?? const <Category>[];
    final c = Theme.of(context).colorScheme;
    return Column(
      children: [
        Expanded(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              _label(type == AccountType.creditCard ? 'Card name' : 'Who lent it?'),
              TextField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  hintText: type == AccountType.creditCard ? 'e.g. Axis Flipkart' : 'e.g. Navi, HDFC Bank',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 18),
              ...switch (type) {
                AccountType.loan => _loanFields(),
                AccountType.creditCard => [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: c.secondaryContainer, borderRadius: BorderRadius.circular(14)),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, color: c.onSecondaryContainer),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "After saving, add this month's bill from the card's page.",
                            style: TextStyle(color: c.onSecondaryContainer),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                AccountType.shortTerm => _shortFields(),
              },
              if (categories.isNotEmpty) ...[
                const SizedBox(height: 18),
                _label('Category (optional)'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final cat in categories)
                      ChoiceChip(
                        label: Text(cat.name),
                        showCheckmark: false,
                        selected: _categoryId == cat.id,
                        onSelected: (_) => setState(() => _categoryId = _categoryId == cat.id ? null : cat.id),
                      ),
                  ],
                ),
              ],
              ..._summary(type),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(type == AccountType.creditCard ? 'Add card' : 'Add loan'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      t,
      style: TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 13,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _money(TextEditingController ctl, String hint, {String prefix = '₹ '}) => TextField(
    controller: ctl,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [_numbers],
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 16, right: 6),
        child: Text(prefix.trim(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
    ),
    onChanged: (_) => setState(() {}),
  );

  Widget _dateButton(String hint) {
    final c = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        alignment: Alignment.centerLeft,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      icon: const Icon(Icons.calendar_today_outlined),
      label: Text(
        _date == null ? hint : shortDate(_date!),
        style: TextStyle(color: _date == null ? c.onSurfaceVariant : c.onSurface),
      ),
      onPressed: () async {
        final now = DateTime.now();
        final d = await showDatePicker(
          context: context,
          initialDate: _date ?? now,
          firstDate: DateTime(now.year - 10),
          lastDate: DateTime(now.year + 30),
        );
        if (d != null) setState(() => _date = d);
      },
    );
  }

  List<Widget> _loanFields() => [
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [_label('Monthly EMI'), _money(_emi, '8,850')],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label('Months'),
              TextField(
                controller: _count,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(hintText: '24'),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
      ],
    ),
    const SizedBox(height: 18),
    _label('First EMI date'),
    _dateButton('When was / is the first EMI?'),
    Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
      child: Text(
        'EMIs before today are marked as paid.',
        style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ),
    const SizedBox(height: 18),
    _label('Loan amount'),
    _money(_principal, '1,60,000'),
    Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        initiallyExpanded: _more,
        onExpansionChanged: (v) => _more = v,
        title: const Text('Interest rate and fees (optional)', style: TextStyle(fontSize: 14)),
        children: [
          Row(
            children: [
              Expanded(child: _money(_rate, 'Rate', prefix: '% ')),
              const SizedBox(width: 12),
              Expanded(child: _money(_fee, 'Processing fee')),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  ];

  List<Widget> _shortFields() => [
    _label('Amount to repay'),
    _money(_repayment, '36,000'),
    const SizedBox(height: 18),
    _label('Repay by'),
    _dateButton('Pick the repayment date'),
    const SizedBox(height: 18),
    _label('Money you received (optional)'),
    _money(_received, '34,215'),
  ];

  /// Live preview of what will be created.
  List<Widget> _summary(AccountType type) {
    final c = Theme.of(context).colorScheme;
    String? line;
    switch (type) {
      case AccountType.loan:
        final emi = parseAmount(_emi.text), n = int.tryParse(_count.text), p = parseAmount(_principal.text);
        if (emi != null && n != null && n > 0) {
          final total = emi * n;
          final extra = p == null ? null : total - p + (parseAmount(_fee.text) ?? 0);
          var paid = 0;
          if (_date != null) {
            final now = DateTime.now();
            for (var i = 0; i < n; i++) {
              final d = DateTime(_date!.year, _date!.month + i, _date!.day);
              if (d.isBefore(DateTime(now.year, now.month, now.day))) paid++;
            }
          }
          line =
              '$n EMIs of ${money(emi)} = ${money(total)}'
              '${extra != null && extra > 0 ? '\nInterest + fees: ${money(extra)}' : ''}'
              '${paid > 0 ? '\n$paid already paid, ${n - paid} to go' : ''}';
        }
      case AccountType.shortTerm:
        final r = parseAmount(_repayment.text), rec = parseAmount(_received.text);
        if (r != null && _date != null) {
          line =
              'Pay ${money(r)} on ${shortDate(_date!)}${rec != null && r > rec ? '\nThis loan costs you ${money(r - rec)}' : ''}';
        }
      case AccountType.creditCard:
        break;
    }
    if (line == null) return const [];
    return [
      const SizedBox(height: 20),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(16)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.summarize_outlined, color: c.onPrimaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                line,
                style: TextStyle(color: c.onPrimaryContainer, fontWeight: FontWeight.w600, height: 1.5),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  Future<void> _save() async {
    final type = _type!;
    final name = _name.text.trim();
    void err(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    if (name.isEmpty) return err(type == AccountType.creditCard ? 'Enter the card name.' : 'Enter who lent it.');
    final store = ref.read(ledgerProvider.notifier);
    String? id;
    switch (type) {
      case AccountType.loan:
        final e = parseAmount(_emi.text), n = int.tryParse(_count.text);
        if (e == null || e == 0) return err('Enter the monthly EMI.');
        if (n == null || n < 1 || n > 360) return err('Enter how many months (1–360).');
        if (_date == null) return err('Pick the first EMI date.');
        setState(() => _saving = true);
        id = await store.addLoan(
          name: name,
          categoryId: _categoryId,
          principal: parseAmount(_principal.text) ?? e * n,
          emi: e,
          instalments: n,
          firstEmiDate: _date!,
          annualRate: double.tryParse(_rate.text),
          processingFee: parseAmount(_fee.text),
        );
      case AccountType.creditCard:
        setState(() => _saving = true);
        id = await store.addCreditCard(name: name, categoryId: _categoryId);
      case AccountType.shortTerm:
        final r = parseAmount(_repayment.text);
        if (r == null || r == 0) return err('Enter the amount to repay.');
        if (_date == null) return err('Pick the repayment date.');
        setState(() => _saving = true);
        id = await store.addShortTerm(
          name: name,
          categoryId: _categoryId,
          repayment: r,
          dueDate: _date!,
          receivedInBank: parseAmount(_received.text),
        );
    }
    if (mounted) context.pushReplacement('/account/$id');
  }
}
