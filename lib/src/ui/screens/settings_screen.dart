import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../../sheets/budget.dart';
import '../../sms/sms_store.dart';
import '../../sheets/spend_log.dart';
import 'home_screen.dart' show editBudget;
import '../widgets/app_lock.dart';
import '../widgets/cloud_card.dart';
import '../widgets/common.dart';
import '../widgets/home_layout.dart';
import '../widgets/tip.dart';
import '../widgets/loan_import_tile.dart';
import '../widgets/reminder_settings.dart';
import 'sheets.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: LedgerView(
        builder: (context, ledger) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 170),
            children: [
              const SectionHeader('Account & backup'),
              const CloudCard(),
              const SectionHeader('Security'),
              Card(
                child: SwitchListTile(
                  secondary: const Icon(Icons.fingerprint),
                  title: const Text('App lock'),
                  subtitle: const Text('Fingerprint, Face ID or phone PIN to open DueTrack'),
                  value: ref.watch(appLockProvider),
                  onChanged: (v) async {
                    final msg = await ref.read(appLockProvider.notifier).set(v);
                    if (msg != null && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                    }
                  },
                ),
              ),
              const SizedBox(height: 8),
              const Card(child: _EmiLogSwitch()),
              const SectionHeader('Reminders'),
              const ReminderSettings(),
              const SectionHeader('Money'),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.savings_outlined),
                  title: const Text('Money set aside'),
                  subtitle: const Text('Compared with what is due this month on Home'),
                  trailing: Text(money(ledger.reserve), style: const TextStyle(fontWeight: FontWeight.w700)),
                  onTap: () => _editReserve(context, ref, ledger.reserve),
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.flag_outlined),
                  title: const Text('Monthly spending limit'),
                  subtitle: const Text('A reminder at 80% and when you go over'),
                  trailing: Text(
                    ref.watch(budgetProvider) == null ? 'Off' : money(ref.watch(budgetProvider)!),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onTap: () => editBudget(context, ref),
                ),
              ),
              const SectionHeader('Your data'),
              if (smsSupported) ...[
                Card(
                  child: SwitchListTile(
                    secondary: const Icon(Icons.sms_outlined),
                    title: const Text('Expenses from bank SMS'),
                    subtitle: const Text('Suggests payments from bank texts. Read only on this phone.'),
                    value: ref.watch(smsSettingsProvider)?.on ?? false,
                    onChanged: (on) async {
                      final n = ref.read(smsSettingsProvider.notifier);
                      if (!on) return n.turnOff();
                      final ok = await n.turnOn();
                      if (!ok && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Allow SMS access for DueTrack in your phone settings to use this.'),
                          ),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
              const LoanImportTile(),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.label_outline),
                  title: const Text('Categories'),
                  subtitle: Text('${ledger.categories.length} · decide if part payments are allowed'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => _CategoriesPage(settings: this))),
                ),
              ),
              const SectionHeader('Appearance'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.tune_rounded),
                      title: const Text('Customize Home'),
                      subtitle: const Text('Choose and reorder what Home shows'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => showHomeLayoutSheet(context),
                    ),
                    ListTile(
                      leading: const Icon(Icons.lightbulb_outline_rounded),
                      title: const Text('Show tips again'),
                      onTap: () {
                        ref.read(seenTipsProvider.notifier).reset();
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(const SnackBar(content: Text('Tips will show again')));
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto)),
                  ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode)),
                  ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode)),
                ],
                selected: {mode},
                onSelectionChanged: (s) => ref.read(themeModeProvider.notifier).set(s.first),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _editReserve(BuildContext context, WidgetRef ref, double current) async {
    final ctl = TextEditingController(text: current == 0 ? '' : current.toStringAsFixed(0));
    final v = await showDialog<double>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Money set aside'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Amount (₹)', helperText: 'Leave blank to clear your reserve.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, parseAmount(ctl.text) ?? 0), child: const Text('Save')),
        ],
      ),
    );
    if (v != null) await ref.read(ledgerProvider.notifier).setReserve(v);
  }

  Future<void> _editCategory(BuildContext context, WidgetRef ref, Category? existing) async {
    final ctl = TextEditingController(text: existing?.name);
    var partial = existing?.allowPartial ?? true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(existing == null ? 'New category' : 'Rename category'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctl,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Category name'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Allow partial payments'),
                value: partial,
                onChanged: (v) => set(() => partial = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true || ctl.text.trim().isEmpty) return;
    try {
      await ref
          .read(ledgerProvider.notifier)
          .upsertCategory(Category(id: existing?.id ?? newId(), name: ctl.text.trim(), allowPartial: partial));
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}

/// Categories on their own page, so Settings stays short.
class _CategoriesPage extends ConsumerWidget {
  final SettingsScreen settings;
  const _CategoriesPage({required this.settings});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        onPressed: () => settings._editCategory(context, ref, null),
        child: const Icon(Icons.add),
      ),
      body: LedgerView(
        builder: (context, ledger) {
          if (ledger.categories.isEmpty) {
            return const EmptyState(
              icon: Icons.label_outline,
              title: 'No categories',
              message: 'Add one such as Friends & Family.',
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final c in ledger.categories)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(c.name),
                    subtitle: Text(c.allowPartial ? 'Part payments allowed' : 'Full payment only'),
                    onTap: () => settings._editCategory(context, ref, c),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (await confirm(
                          context,
                          title: 'Delete ${c.name}?',
                          message: 'Loans in it are kept.',
                          action: 'Delete',
                        )) {
                          await ref.read(ledgerProvider.notifier).deleteCategory(c.id);
                        }
                      },
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _EmiLogSwitch extends StatefulWidget {
  const _EmiLogSwitch();

  @override
  State<_EmiLogSwitch> createState() => _EmiLogSwitchState();
}

class _EmiLogSwitchState extends State<_EmiLogSwitch> {
  bool _on = true;

  @override
  void initState() {
    super.initState();
    EmiLogPref.get().then((v) {
      if (mounted) setState(() => _on = v);
    });
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
    secondary: const Icon(Icons.playlist_add_check),
    title: const Text('Add paid EMIs to my sheet'),
    subtitle: const Text('Logs them in your spending log, category EMI'),
    value: _on,
    onChanged: (v) {
      setState(() => _on = v);
      EmiLogPref.set(v);
    },
  );
}
