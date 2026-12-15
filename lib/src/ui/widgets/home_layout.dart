import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The blocks Home can show, in the user's order, each on or off.
typedef HomeSection = ({String id, bool on});

const homeSectionNames = {
  'briefing': ('Your day', "What's due, today's workout, Ask DueTrack", Icons.wb_sunny_rounded),
  'summary': ('This month', 'Left to pay, debt-free date', Icons.donut_large_rounded),
  'cashflow': ('Till payday', 'Salary minus EMIs and spending', Icons.account_balance_wallet_rounded),
  'spending': ('Spending', "This month's spending and limit", Icons.receipt_long_rounded),
  'loans': ('Loan cards', 'Your loans as a card stack', Icons.style_rounded),
  'goals': ('Savings goals', "What you're saving for", Icons.savings_rounded),
  'people': ('Lent & owed', 'Money with friends and family', Icons.handshake_rounded),
  'subs': ('Subscriptions', 'What renews and when', Icons.autorenew_rounded),
  'gym': ('Gym', "Today's workout and your week", Icons.fitness_center_rounded),
};

final homeLayoutProvider = NotifierProvider<HomeLayout, List<HomeSection>>(HomeLayout.new);

class HomeLayout extends Notifier<List<HomeSection>> {
  static const _key = 'duetrack.homeLayout';
  static final _default = [for (final id in homeSectionNames.keys) (id: id, on: true)];

  @override
  List<HomeSection> build() {
    SharedPreferences.getInstance().then((p) {
      final raw = p.getString(_key);
      if (raw == null) return;
      final saved = [
        for (final part in raw.split(','))
          if (homeSectionNames.containsKey(part.split(':').first)) (id: part.split(':').first, on: part.endsWith(':1')),
      ];
      // Sections added in later versions go at the end, switched on.
      for (final id in homeSectionNames.keys) {
        if (saved.any((s) => s.id == id)) continue;
        // The briefing belongs at the top; anything else new goes last.
        if (id == 'briefing') {
          saved.insert(0, (id: id, on: true));
        } else if (id == 'people' || id == 'subs') {
          // Next to savings goals: the other money that isn't loans.
          final at = saved.indexWhere((s) => s.id == (id == 'people' ? 'goals' : 'people'));
          saved.insert(at < 0 ? saved.length : at + 1, (id: id, on: true));
        } else if (id == 'cashflow') {
          // Right under the month's loan summary.
          final at = saved.indexWhere((s) => s.id == 'summary');
          saved.insert(at < 0 ? saved.length : at + 1, (id: id, on: true));
        } else {
          saved.add((id: id, on: true));
        }
      }
      state = saved;
    });
    return _default;
  }

  Future<void> _save() async =>
      (await SharedPreferences.getInstance()).setString(_key, state.map((s) => '${s.id}:${s.on ? 1 : 0}').join(','));

  void toggle(String id) {
    state = [for (final s in state) s.id == id ? (id: s.id, on: !s.on) : s];
    _save();
  }

  void move(int from, int to) {
    final list = [...state];
    final item = list.removeAt(from);
    list.insert(to > from ? to - 1 : to, item);
    state = list;
    _save();
  }

  void reset() {
    state = _default;
    _save();
  }
}

/// Bottom sheet: drag to reorder Home's blocks, switch them on or off.
Future<void> showHomeLayoutSheet(BuildContext context) =>
    showModalBottomSheet(context: context, useRootNavigator: true, builder: (_) => const _HomeLayoutSheet());

class _HomeLayoutSheet extends ConsumerWidget {
  const _HomeLayoutSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(homeLayoutProvider);
    final c = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Customize Home', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  ),
                  TextButton(
                    onPressed: () => ref.read(homeLayoutProvider.notifier).reset(),
                    child: const Text('Reset'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Drag to reorder. Switch off what you don\'t need.',
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
              ),
            ),
            const SizedBox(height: 8),
            ReorderableListView(
              shrinkWrap: true,
              buildDefaultDragHandles: false,
              physics: const NeverScrollableScrollPhysics(),
              onReorder: ref.read(homeLayoutProvider.notifier).move,
              children: [
                for (final (i, s) in layout.indexed)
                  ListTile(
                    key: ValueKey(s.id),
                    leading: ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_indicator_rounded)),
                    title: Text(homeSectionNames[s.id]!.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(homeSectionNames[s.id]!.$2),
                    trailing: Switch(value: s.on, onChanged: (_) => ref.read(homeLayoutProvider.notifier).toggle(s.id)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
