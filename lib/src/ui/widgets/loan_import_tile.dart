import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/store.dart';
import '../../sheets/loan_import.dart';
import '../../sheets/sheet_table.dart';
import '../../sheets/sheets_api.dart';
import '../../sheets/sheets_store.dart';
import '../theme.dart';

/// Finds a loan tracker tab in the connected sheets and adds its active loans.
class LoanImportTile extends ConsumerStatefulWidget {
  const LoanImportTile({super.key});

  @override
  ConsumerState<LoanImportTile> createState() => _LoanImportTileState();
}

class _LoanImportTileState extends ConsumerState<LoanImportTile> {
  bool _busy = false;

  Future<(String, List<ImportedLoan>)?> _find() async {
    final src = ref.read(sheetSourceProvider);
    final sheets = await ref.read(connectedSheetsProvider.future);
    for (final s in sheets) {
      final info = await src.info(s.id);
      // Tabs named like loans first, then the rest.
      final tabs = [...info.tabs]..sort((a, b) => (b.title.toLowerCase().contains('loan') ? 1 : 0) - (a.title.toLowerCase().contains('loan') ? 1 : 0));
      for (final tab in tabs) {
        final t = SheetTable.analyze(await src.values(s.id, tab), const []);
        if (isLoanTrackTab(t)) return ('${tab.title} in ${info.title}', parseLoanTrack(t));
      }
    }
    return null;
  }

  Future<void> _run() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final found = await _find();
      if (!mounted) return;
      if (found == null || found.$2.isEmpty) {
        messenger.showSnackBar(const SnackBar(
          content: Text('No loan tab found. Connect a sheet with "Loan Name" and "EMI" columns first.'),
        ));
        return;
      }
      final (where, loans) = found;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Add ${loans.length} active loans?'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('From $where. Loans already in DueTrack are skipped.'),
              const SizedBox(height: 12),
              for (final l in loans)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('• ${l.name} · ${money(l.emi)}/month', style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add loans')),
          ],
        ),
      );
      if (ok != true) return;
      final store = ref.read(ledgerProvider.notifier);
      var added = 0;
      for (final l in loans) {
        if (await store.importLoan(l)) added++;
      }
      final skipped = loans.length - added;
      messenger.showSnackBar(SnackBar(
        content: Text('Added $added loan${added == 1 ? '' : 's'}${skipped > 0 ? ' ($skipped already there)' : ''}'),
      ));
    } on SheetsException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not import: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: _busy
            ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.download_outlined),
        title: const Text('Import loans from sheet'),
        subtitle: const Text('Adds the active loans from your loan tracker tab'),
        onTap: _busy ? null : _run,
      ),
    );
  }
}
