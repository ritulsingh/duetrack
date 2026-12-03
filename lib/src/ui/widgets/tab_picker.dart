import 'package:flutter/material.dart';

import '../../sheets/sheets_api.dart';

/// The tabs the user picked. [pickTabs] returns null when they cancel.
class TabPickResult {
  final List<int>? tabs; // null = all tabs
  const TabPickResult(this.tabs);
}

Future<TabPickResult?> pickTabs(
  BuildContext context, {
  required SpreadsheetInfo info,
  List<int>? initial,
  String action = 'Show tabs',
}) {
  return showModalBottomSheet<TabPickResult>(
    context: context,
    useRootNavigator: true, // above the floating tab bar
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _TabPicker(info: info, initial: initial, action: action),
  );
}

class _TabPicker extends StatefulWidget {
  final SpreadsheetInfo info;
  final List<int>? initial;
  final String action;
  const _TabPicker({required this.info, required this.initial, required this.action});

  @override
  State<_TabPicker> createState() => _TabPickerState();
}

class _TabPickerState extends State<_TabPicker> {
  late final Set<int> _selected;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final all = widget.info.tabs.map((t) => t.gid);
    // Nothing chosen before: start empty for big sheets, so the user picks
    // just what they need; small sheets start with everything ticked.
    _selected = widget.initial != null
        ? widget.initial!.toSet()
        : (widget.info.tabs.length > 8 ? <int>{} : all.toSet());
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tabs = widget.info.tabs;
    final q = _query.toLowerCase();
    final shown = tabs.where((t) => q.isEmpty || t.title.toLowerCase().contains(q)).toList();
    final allShownSelected = shown.isNotEmpty && shown.every((t) => _selected.contains(t.gid));
    return SizedBox(
      height: MediaQuery.of(context).size.height * .85,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Which tabs do you work with?',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '${widget.info.title} has ${tabs.length} tabs. Only the ones you pick appear in the app.',
                  style: TextStyle(color: c.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (tabs.length > 6)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextField(
                decoration: const InputDecoration(hintText: 'Search tabs', prefixIcon: Icon(Icons.search)),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: Row(
              children: [
                TextButton(
                  onPressed: shown.isEmpty
                      ? null
                      : () => setState(() {
                          if (allShownSelected) {
                            _selected.removeAll(shown.map((t) => t.gid));
                          } else {
                            _selected.addAll(shown.map((t) => t.gid));
                          }
                        }),
                  child: Text(
                    allShownSelected ? 'Clear${q.isEmpty ? ' all' : ''}' : 'Select ${q.isEmpty ? 'all' : 'these'}',
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text('${_selected.length} selected', style: TextStyle(color: c.onSurfaceVariant)),
                ),
              ],
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? Center(
                    child: Text('No tabs match "$_query".', style: TextStyle(color: c.onSurfaceVariant)),
                  )
                : ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final t = shown[i];
                      return CheckboxListTile(
                        value: _selected.contains(t.gid),
                        title: Text(t.title),
                        controlAffinity: ListTileControlAffinity.leading,
                        onChanged: (v) => setState(() => v == true ? _selected.add(t.gid) : _selected.remove(t.gid)),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: FilledButton(
              onPressed: _selected.isEmpty
                  ? null
                  : () {
                      final all = _selected.length == tabs.length;
                      // Keep the spreadsheet's tab order.
                      final ordered = [
                        for (final t in tabs)
                          if (_selected.contains(t.gid)) t.gid,
                      ];
                      Navigator.pop(context, TabPickResult(all ? null : ordered));
                    },
              child: Text(_selected.isEmpty ? 'Pick at least one tab' : '${widget.action} (${_selected.length})'),
            ),
          ),
        ],
      ),
    );
  }
}
