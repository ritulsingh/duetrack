import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../notifications/reminder_prefs.dart';
import '../../sheets/category_guess.dart';
import '../../sheets/google_auth.dart';
import '../../sheets/sheet_table.dart';
import '../../sheets/spend_log.dart';
import '../../sms/sms_store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/spend_setup.dart';
import '../widgets/tip.dart';
import '../widgets/voice_add.dart';

/// Add an expense in a couple of taps: amount (keypad opens straight away),
/// what it was (optional), a category chip and the day. "All fields" opens
/// the full form for the sheet's other columns.
class QuickAddScreen extends ConsumerStatefulWidget {
  /// Filled in already, from a bank SMS or what you said.
  final double? amount;
  final String? description;
  final DateTime? date;

  /// How it was paid, if known (from a bank SMS), e.g. "HDFC UPI".
  final String? via;

  /// The bank SMS this came from (tapped from its notification): used to
  /// pick "Paid via" and to stop suggesting it once saved.
  final ({String id, String sender, String body})? sms;

  /// Save as soon as the sheet is ready (a reply typed into a reminder).
  final bool autoSave;
  const QuickAddScreen({
    super.key,
    this.amount,
    this.description,
    this.date,
    this.via,
    this.sms,
    this.autoSave = false,
  });

  @override
  ConsumerState<QuickAddScreen> createState() => _QuickAddScreenState();
}

class _QuickAddScreenState extends ConsumerState<QuickAddScreen> {
  final _amount = TextEditingController();
  final _desc = TextEditingController();
  String? _problem;
  LogTarget? _target;
  List<String> _choices = const [];
  List<({String desc, String cat})> _history = const [];
  String? _cat;
  bool _catPicked = false; // chosen by hand, so stop guessing
  bool _guessed = false;
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  bool _saving = false;

  /// Other list columns, like "Paid via", and what's picked in each.
  List<SheetColumn> _extraCols = const [];
  final Map<int, String> _extra = {};

  @override
  void initState() {
    super.initState();
    final a = widget.amount;
    if (a != null) _amount.text = a == a.roundToDouble() ? a.round().toString() : a.toStringAsFixed(2);
    if (widget.description != null) _desc.text = widget.description!;
    if (widget.date != null) _date = DateUtils.dateOnly(widget.date!);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _amount.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!ref.read(googleAuthProvider).signedIn) {
      setState(() => _problem = 'Sign in with Google to add expenses to your sheet.');
      return;
    }
    try {
      final t = await findSpendLog(ref);
      if (!mounted) return;
      if (t == null) {
        setState(() => _problem = 'No spending sheet yet.');
        return;
      }
      final history = categoryHistory(t.table);
      // The sheet's categories, most used first; else the ones seen so far.
      final counts = <String, int>{};
      for (final h in history) {
        counts[h.cat] = (counts[h.cat] ?? 0) + 1;
      }
      final choices = t.table.tagColumn?.choices.isNotEmpty == true
          ? t.table.tagColumn!.choices
          : (counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!)));
      final last = await LastCategoryPref.get();
      final extraCols = t.table.choiceColumns;
      final picks = <int, String>{};
      for (final col in extraCols) {
        final sms = widget.sms;
        final fromSms = widget.via != null && col.choices.contains(widget.via)
            ? widget.via
            : sms == null
            ? null
            : choiceForSms(col.choices, sms.sender, sms.body);
        final remembered = await LastCategoryPref.getFor(col.header);
        final v = fromSms ?? (col.choices.contains(remembered) ? remembered : null);
        if (v != null) picks[col.index] = v;
      }
      if (!mounted) return;
      setState(() {
        _target = t;
        _history = history;
        _choices = choices;
        _cat = choices.contains(last) ? last : null;
        _extraCols = extraCols;
        _extra
          ..clear()
          ..addAll(picks);
      });
      if (_desc.text.isNotEmpty) _onDescription(_desc.text);
      if (widget.autoSave && (_value ?? 0) > 0) await _save();
    } catch (e) {
      if (mounted) setState(() => _problem = 'Could not open your sheet. ${friendlyError(e)}');
    }
  }

  void _onDescription(String v) {
    if (_catPicked) return;
    final g = guessCategory(v, history: _history, choices: _choices);
    if (g != null && g != _cat) {
      setState(() {
        _cat = g;
        _guessed = true;
      });
    }
  }

  double? get _value => double.tryParse(_amount.text.replaceAll(',', '').trim());

  Future<void> _save() async {
    final v = _value;
    final t = _target;
    if (v == null || v <= 0 || t == null) return;
    setState(() => _saving = true);
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final w = await addExpense(
        ref,
        t,
        amount: v,
        description: _desc.text.trim(),
        category: _cat,
        date: _date,
        extra: _extra,
      );
      for (final col in _extraCols) {
        final pick = _extra[col.index];
        if (pick != null) await LastCategoryPref.setFor(col.header, pick);
      }
      await ref.read(lastLoggedProvider.notifier).markToday();
      if (widget.sms != null) await ref.read(smsSettingsProvider.notifier).handle([widget.sms!.id]);
      if (_cat != null) await LastCategoryPref.set(_cat!);
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Added ${money(v)}${_cat == null ? '' : ' · $_cat'} to ${t.tab.title}'),
            duration: const Duration(seconds: 6),
            persist: false,
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                try {
                  await clearCells(container, t, w.row, w.columns);
                  messenger.showSnackBar(SnackBar(content: Text('Removed ${money(v)} from ${t.tab.title}')));
                } catch (e) {
                  messenger.showSnackBar(SnackBar(content: Text('Could not undo. ${friendlyError(e)}')));
                }
              },
            ),
          ),
        );
      context.pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showError(context, e);
      }
    }
  }

  /// Fill the form from what was said.
  Future<void> _voice() async {
    final s = await listenForExpense(context);
    if (s == null || !mounted) return;
    setState(() {
      final a = s.amount!;
      _amount.text = a == a.roundToDouble() ? a.round().toString() : a.toStringAsFixed(2);
      if (s.description.isNotEmpty) _desc.text = s.description;
      if (s.date != null) _date = DateUtils.dateOnly(s.date!);
    });
    if (s.description.isNotEmpty) _onDescription(s.description);
  }

  void _allFields() {
    final t = _target;
    if (t == null) return;
    context.pushReplacement(
      Uri(path: '/sheet/${t.sheetId}/row', queryParameters: {'tab': t.tab.title, 'gid': '${t.tab.gid}'}).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    // A sheet was just created, or the user signed in from the card below.
    ref.listen(spendLogProvider, (_, next) {
      if (_problem != null && next.value != null) {
        setState(() => _problem = null);
        _load();
      }
    });
    ref.listen(googleAuthProvider.select((a) => a.signedIn), (_, signedIn) {
      if (signedIn && _problem != null) {
        setState(() => _problem = null);
        _load();
      }
    });

    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add expense'),
        actions: [
          if (_target != null)
            IconButton(tooltip: 'Say it', icon: const Icon(Icons.mic_none_rounded), onPressed: _voice),
          if (_target != null) TextButton(onPressed: _allFields, child: const Text('All fields')),
        ],
      ),
      body: _problem != null
          ? ListView(padding: const EdgeInsets.all(16), children: const [SpendSetupCard()])
          : _target == null
          ? const SkeletonList(rows: 4, header: false)
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    children: [
                      const Tip(
                        'quickadd',
                        'Type what it was, like "Swiggy" or "Uber", and the category is picked for you. Or tap the mic and just say it.',
                      ),
                      // Amount, centred with the ₹ right beside it
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            '₹',
                            style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: c.onSurfaceVariant),
                          ),
                          const SizedBox(width: 6),
                          IntrinsicWidth(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 40),
                              child: TextField(
                                controller: _amount,
                                autofocus: widget.amount == null,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                                onChanged: (_) => setState(() {}),
                                style: TextStyle(
                                  fontSize: 48,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1,
                                  fontFeatures: tabular,
                                ),
                                decoration: const InputDecoration(
                                  hintText: '0',
                                  filled: false,
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(vertical: 8),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // What it was
                      TextField(
                        controller: _desc,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: _onDescription,
                        decoration: const InputDecoration(
                          hintText: 'What was it? (optional)',
                          prefixIcon: Icon(Icons.edit_outlined),
                        ),
                      ),
                      const SizedBox(height: 20),
                      // Category
                      Row(
                        children: [
                          Text(
                            'Category',
                            style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.w600),
                          ),
                          if (_guessed && !_catPicked && _cat != null) ...[
                            const SizedBox(width: 8),
                            Icon(Icons.auto_awesome, size: 14, color: c.primary),
                            const SizedBox(width: 3),
                            Text('guessed', style: TextStyle(color: c.primary, fontSize: 12)),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final ch in {..._choices.take(10), ?_cat})
                            ChoiceChip(
                              label: Text(ch),
                              selected: ch == _cat,
                              showCheckmark: false,
                              onSelected: (on) => setState(() {
                                _cat = on ? ch : null;
                                _catPicked = true;
                              }),
                            ),
                          ActionChip(
                            avatar: const Icon(Icons.add, size: 16),
                            label: const Text('New'),
                            onPressed: _newCategory,
                          ),
                        ],
                      ),
                      // How it was paid, and any other list columns
                      for (final col in _extraCols) ...[
                        const SizedBox(height: 20),
                        Text(
                          col.header,
                          style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final ch in col.choices.take(20))
                              ChoiceChip(
                                label: Text(ch),
                                selected: _extra[col.index] == ch,
                                showCheckmark: false,
                                onSelected: (on) =>
                                    setState(() => on ? _extra[col.index] = ch : _extra.remove(col.index)),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 20),
                      // Day
                      Text(
                        'When',
                        style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          _dayChip('Today', DateUtils.dateOnly(DateTime.now())),
                          _dayChip('Yesterday', DateUtils.dateOnly(DateTime.now().subtract(const Duration(days: 1)))),
                          ActionChip(
                            avatar: const Icon(Icons.calendar_today_outlined, size: 16),
                            label: Text(_isRecent ? 'Pick a date' : DateFormat('d MMM').format(_date)),
                            onPressed: _pickDate,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: FilledButton(
                      onPressed: (_value ?? 0) > 0 && !_saving ? _save : null,
                      child: _saving
                          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Text((_value ?? 0) > 0 ? 'Add ${money(_value!)}' : 'Enter an amount'),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  bool get _isRecent {
    final today = DateUtils.dateOnly(DateTime.now());
    return _date == today || _date == today.subtract(const Duration(days: 1));
  }

  Widget _dayChip(String label, DateTime d) => ChoiceChip(
    label: Text(label),
    selected: _date == d,
    showCheckmark: false,
    onSelected: (_) => setState(() => _date = d),
  );

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(DateTime.now().year - 2),
      lastDate: DateTime.now(),
    );
    if (d != null) setState(() => _date = DateUtils.dateOnly(d));
  }

  Future<void> _newCategory() async {
    final ctrl = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('New category'),
        content: TextField(controller: ctrl, autofocus: true, textCapitalization: TextCapitalization.words),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Add')),
        ],
      ),
    );
    if (v == null || v.isEmpty) return;
    setState(() {
      if (!_choices.contains(v)) _choices = [..._choices, v];
      _cat = v;
      _catPicked = true;
    });
  }
}
