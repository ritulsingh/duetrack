import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/store.dart';
import '../../sheets/loan_import.dart';
import '../../sheets/sheet_table.dart';
import '../../sheets/sheets_api.dart';
import '../../sheets/sheets_store.dart';
import '../theme.dart';
import 'common.dart';

/// Finds a loan tracker tab in the connected sheets and adds its loans,
/// active and paid off.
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
      final tabs = [...info.tabs]
        ..sort(
          (a, b) => (b.title.toLowerCase().contains('loan') ? 1 : 0) - (a.title.toLowerCase().contains('loan') ? 1 : 0),
        );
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
        messenger.showSnackBar(
          const SnackBar(content: Text('No loan tab found. Connect a sheet with "Loan Name" and "EMI" columns first.')),
        );
        return;
      }
      final (where, all) = found;
      final store = ref.read(ledgerProvider.notifier);
      final loans = all.where((l) => !store.isImported(l)).toList();
      final already = all.length - loans.length;
      if (loans.isEmpty) {
        messenger.showSnackBar(SnackBar(content: Text('All ${all.length} loans from $where are already in DueTrack')));
        return;
      }
      final active = loans.where((l) => !l.paidOff).toList();
      final done = loans.where((l) => l.paidOff).toList();
      Widget line(ImportedLoan l, String detail) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text('• ${l.name} · $detail', style: const TextStyle(fontWeight: FontWeight.w600)),
      );
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Add ${loans.length} ${loans.length == 1 ? 'loan' : 'loans'}?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  already == 0
                      ? 'From $where.'
                      : 'From $where. $already already in DueTrack ${already == 1 ? 'is' : 'are'} left out.',
                ),
                if (active.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text('Active (${active.length})', style: Theme.of(c).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  for (final l in active) line(l, '${money(l.emi)}/month'),
                ],
                if (done.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text('Paid off (${done.length})', style: Theme.of(c).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  for (final l in done)
                    line(
                      l,
                      '${money(l.principal)}${l.start == null ? '' : ' · ${DateFormat('MMM yyyy').format(l.start!)}'}',
                    ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add loans')),
          ],
        ),
      );
      if (ok != true) return;
      var added = 0;
      for (final l in loans) {
        if (await store.importLoan(l)) added++;
      }
      final skipped = loans.length - added;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Added $added loan${added == 1 ? '' : 's'}${skipped > 0 ? ' ($skipped already there)' : ''}'),
        ),
      );
    } on SheetsException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not import. ${friendlyError(e)}')));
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
        subtitle: const Text('Adds your active and paid-off loans from your loan tracker tab'),
        onTap: _busy ? null : _run,
      ),
    );
  }
}
