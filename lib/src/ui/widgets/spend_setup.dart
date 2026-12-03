import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../sheets/google_auth.dart';
import '../../sheets/spend_log.dart';
import 'common.dart';

/// Hidden once the user taps "Not now" on Home.
final spendSetupHiddenProvider = NotifierProvider<_Hidden, bool>(_Hidden.new);

class _Hidden extends Notifier<bool> {
  static const _key = 'duetrack.spendSetupHidden';
  @override
  bool build() {
    SharedPreferences.getInstance().then((p) => state = p.getBool(_key) ?? false);
    return true; // stay hidden until we know
  }

  Future<void> hide() async {
    state = true;
    await (await SharedPreferences.getInstance()).setBool(_key, true);
  }
}

/// Offers a spending sheet to people who don't have one: make one in a tap,
/// or connect their own.
class SpendSetupCard extends ConsumerStatefulWidget {
  /// On Home it can be put away with "Not now".
  final bool dismissible;
  const SpendSetupCard({super.key, this.dismissible = false});

  @override
  ConsumerState<SpendSetupCard> createState() => _SpendSetupCardState();
}

class _SpendSetupCardState extends ConsumerState<SpendSetupCard> {
  bool _busy = false;

  Future<void> _create() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final name = await createSpendLog(ref);
      messenger.showSnackBar(SnackBar(content: Text('Created "$name" in your Google Drive')));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final signedIn = ref.watch(googleAuthProvider).signedIn;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.receipt_long_rounded, size: 20, color: c.onPrimaryContainer),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('Track your spending too', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              signedIn
                  ? 'Get a simple spending sheet in your Google Drive. Add expenses here, see your monthly total, and log paid EMIs automatically.'
                  : 'Sign in with Google to keep a spending sheet: add expenses here, see your monthly total, and log paid EMIs automatically.',
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (signedIn)
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
                    onPressed: _busy ? null : _create,
                    child: _busy
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Create a sheet for me'),
                  )
                else
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
                    onPressed: () => ref.read(googleAuthProvider.notifier).signIn(),
                    child: const Text('Sign in with Google'),
                  ),
                if (signedIn) TextButton(onPressed: () => context.go('/sheets'), child: const Text('Use my own sheet')),
                if (widget.dismissible)
                  TextButton(
                    onPressed: () => ref.read(spendSetupHiddenProvider.notifier).hide(),
                    style: TextButton.styleFrom(foregroundColor: c.onSurfaceVariant),
                    child: const Text('Not now'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
