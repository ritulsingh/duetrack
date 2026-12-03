import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tips already dismissed (null while loading).
final seenTipsProvider = NotifierProvider<SeenTips, Set<String>?>(SeenTips.new);

class SeenTips extends Notifier<Set<String>?> {
  static const _key = 'duetrack.seenTips';

  @override
  Set<String>? build() {
    SharedPreferences.getInstance().then((p) => state = (p.getStringList(_key) ?? const []).toSet());
    return null;
  }

  Future<void> dismiss(String id) async {
    state = {...?state, id};
    await (await SharedPreferences.getInstance()).setStringList(_key, state!.toList());
  }

  /// Shows every tip again (from Profile).
  Future<void> reset() async {
    state = {};
    await (await SharedPreferences.getInstance()).remove(_key);
  }
}

/// A one-time hint about a gesture or feature. Gone for good after "Got it".
class Tip extends ConsumerWidget {
  final String id;
  final String text;
  final IconData icon;
  final EdgeInsets margin;
  const Tip(
    this.id,
    this.text, {
    super.key,
    this.icon = Icons.lightbulb_outline_rounded,
    this.margin = const EdgeInsets.only(bottom: 10),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seen = ref.watch(seenTipsProvider);
    final show = seen != null && !seen.contains(id);
    final c = Theme.of(context).colorScheme;
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      child: !show
          ? const SizedBox(width: double.infinity)
          : Container(
              margin: margin,
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
              decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: c.onPrimaryContainer),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(text, style: TextStyle(color: c.onPrimaryContainer, fontSize: 13, height: 1.35)),
                  ),
                  TextButton(
                    onPressed: () => ref.read(seenTipsProvider.notifier).dismiss(id),
                    style: TextButton.styleFrom(
                      foregroundColor: c.onPrimaryContainer,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Got it'),
                  ),
                ],
              ),
            ),
    );
  }
}
