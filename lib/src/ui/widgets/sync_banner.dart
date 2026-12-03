import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sheets/sheet_cache.dart';

/// A quiet line when sheets are showing saved data or entries are waiting
/// to be written. Nothing when all is synced.
class SyncBanner extends ConsumerWidget {
  const SyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sheetSyncProvider);
    if (!s.offline && s.pending == 0) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    final text = [
      if (s.offline) "You're offline · showing saved sheet data",
      if (s.pending > 0) '${s.pending} ${s.pending == 1 ? 'entry' : 'entries'} will sync when you\'re back online',
    ].join('\n');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: c.secondaryContainer, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Icon(
            s.offline ? Icons.cloud_off_rounded : Icons.cloud_upload_outlined,
            size: 18,
            color: c.onSecondaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: TextStyle(color: c.onSecondaryContainer, fontSize: 12.5, height: 1.35)),
          ),
        ],
      ),
    );
  }
}
