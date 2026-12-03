import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../cloud/cloud_sync.dart';
import '../../sheets/google_auth.dart';

/// Shows whether loans are backed up to the cloud, and turns it on.
class CloudCard extends ConsumerWidget {
  const CloudCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cloud = ref.watch(cloudSyncProvider);
    final auth = ref.watch(googleAuthProvider);
    final c = Theme.of(context).colorScheme;

    final (IconData icon, Color color, String title, String sub) = switch (cloud.status) {
      CloudStatus.synced => (
        Icons.cloud_done_outlined,
        Colors.green.shade600,
        'Backed up to the cloud',
        '${cloud.email ?? ''}${cloud.lastSynced == null ? '' : ' · synced ${DateFormat('h:mm a').format(cloud.lastSynced!)}'}',
      ),
      CloudStatus.syncing => (Icons.cloud_sync_outlined, c.primary, 'Syncing…', cloud.email ?? ''),
      CloudStatus.offline => (
        Icons.cloud_off_outlined,
        Colors.orange.shade700,
        'Offline',
        'Changes are saved on this phone and will sync when you are back online.',
      ),
      CloudStatus.error => (Icons.error_outline, c.error, 'Sync problem', cloud.error ?? 'Try again later.'),
      CloudStatus.unavailable => (
        Icons.phone_android,
        c.outline,
        'Saved on this phone only',
        'Cloud backup is not available in this build.',
      ),
      CloudStatus.signedOut => (
        Icons.cloud_upload_outlined,
        c.outline,
        'Saved on this phone only',
        auth.signedIn
            ? 'Sign in again once to turn on cloud backup for your loans.'
            : 'Sign in with Google to back up your loans and use them on any phone.',
      ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              leading: Icon(icon, color: color),
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(sub),
            ),
            if (cloud.status == CloudStatus.signedOut && auth.configured)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: FilledButton.icon(
                  onPressed: () => ref.read(googleAuthProvider.notifier).signIn(),
                  icon: const Icon(Icons.login),
                  label: const Text('Turn on cloud backup'),
                ),
              ),
            if (auth.error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(auth.error!, style: TextStyle(color: c.error, fontSize: 12)),
              ),
          ],
        ),
      ),
    );
  }
}
