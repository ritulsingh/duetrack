import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../sheets/google_auth.dart';
import '../../sheets/sheets_store.dart';
import '../widgets/common.dart';
import '../widgets/profile_button.dart';
import '../widgets/motion.dart';
import '../widgets/tab_picker.dart';
import 'sheets.dart';

class SheetsScreen extends ConsumerWidget {
  const SheetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sheets = ref.watch(connectedSheetsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sheets'),
        actions: [
          IconButton(
            tooltip: 'Connect a sheet',
            icon: const Icon(Icons.add_link_rounded),
            onPressed: () => _connect(context, ref),
          ),
          const ProfileButton(),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => refreshSheets(ref),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 170),
          children: [
            const _AccountCard(),
            const SizedBox(height: 8),
            ...sheets.when(
              loading: () => [const Center(child: CircularProgressIndicator())],
              error: (e, _) => [
                ErrorState(title: 'Could not load your sheets', error: e, onRetry: () => refreshSheets(ref)),
              ],
              data: (list) => list.isEmpty
                  ? [
                      const EmptyState(
                        icon: Icons.table_chart_outlined,
                        title: 'No sheets connected',
                        message: 'Tap the link icon at the top and paste a Google Sheets link.',
                      ),
                    ]
                  : [
                      for (final (i, s) in list.indexed)
                        FadeSlideIn(
                          index: i,
                          child: Pressable(child: _SheetCard(sheet: s)),
                        ),
                    ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _connect(BuildContext context, WidgetRef ref) async {
    final ctl = TextEditingController();
    final link = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Connect a sheet'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.url,
          autocorrect: false,
          maxLines: 3,
          minLines: 1,
          decoration: const InputDecoration(
            labelText: 'Google Sheets link',
            hintText: 'https://docs.google.com/spreadsheets/d/…',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('Connect')),
        ],
      ),
    );
    if (link == null || link.trim().isEmpty || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('Opening sheet…'), duration: Duration(seconds: 1)));
    final store = ref.read(connectedSheetsProvider.notifier);
    try {
      final info = await store.inspect(link);
      if (!context.mounted) return;
      List<int>? tabs;
      if (info.tabs.length > 1) {
        final pick = await pickTabs(context, info: info, initial: store.byId(info.id)?.tabs);
        if (pick == null || !context.mounted) return; // cancelled: nothing saved
        tabs = pick.tabs;
      }
      final s = await store.save(info, tabs);
      ref.invalidate(spreadsheetInfoProvider(s.id));
      if (context.mounted) context.push('/sheet/${s.id}');
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }
}

/// One line: who is signed in, with sign out in a menu. Signed out, it
/// explains why signing in helps and offers the button.
class _AccountCard extends ConsumerWidget {
  const _AccountCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(googleAuthProvider);
    final c = Theme.of(context).colorScheme;
    final a = auth.profile;
    if (!auth.configured) return const SizedBox.shrink();
    if (a == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Sign in to add and edit rows', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                'Without signing in, sheets shared by link open view-only.',
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => ref.read(googleAuthProvider.notifier).signIn(),
                icon: const Icon(Icons.login),
                label: const Text('Sign in with Google'),
              ),
              if (auth.error != null) ...[
                const SizedBox(height: 8),
                Text(auth.error!, style: TextStyle(color: c.error, fontSize: 13)),
              ],
            ],
          ),
        ),
      );
    }
    return Row(
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: c.primaryContainer,
          backgroundImage: a.photoUrl != null ? NetworkImage(a.photoUrl!) : null,
          child: a.photoUrl == null ? Icon(Icons.person_outline, size: 16, color: c.onPrimaryContainer) : null,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Signed in as ${a.email}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
          ),
        ),
        PopupMenuButton<String>(
          icon: Icon(Icons.more_horiz, color: c.onSurfaceVariant),
          onSelected: (_) async {
            if (await confirm(
              context,
              title: 'Sign out?',
              message:
                  'Sheets will open view-only and cloud backup stops until you sign in again. Your data stays on this phone.',
              action: 'Sign out',
            )) {
              await ref.read(googleAuthProvider.notifier).signOut();
            }
          },
          itemBuilder: (_) => const [PopupMenuItem(value: 'out', child: Text('Sign out'))],
        ),
      ],
    );
  }
}

/// A connected sheet with one-tap shortcuts into each of its tabs.
class _SheetCard extends ConsumerWidget {
  final ConnectedSheet sheet;
  const _SheetCard({required this.sheet});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final info = ref.watch(spreadsheetInfoProvider(sheet.id)).value;
    final tabs = info == null ? null : sheet.visibleTabs(info.tabs);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/sheet/${sheet.id}'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.grid_on_rounded, color: Colors.green.shade600, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sheet.title,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text('Google Sheets', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert, color: c.onSurfaceVariant),
                    onSelected: (v) async {
                      if (v == 'remove' &&
                          await confirm(
                            context,
                            title: 'Remove ${sheet.title} from DueTrack?',
                            message: 'The sheet itself is not changed. You can connect it again any time.',
                            action: 'Remove',
                          )) {
                        await ref.read(connectedSheetsProvider.notifier).remove(sheet.id);
                      }
                    },
                    itemBuilder: (_) => const [PopupMenuItem(value: 'remove', child: Text('Remove from app'))],
                  ),
                ],
              ),
              if (tabs != null && tabs.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in tabs)
                      ActionChip(
                        avatar: Icon(Icons.tab_outlined, size: 16, color: c.primary),
                        label: Text(t.title),
                        onPressed: () => context.push(
                          Uri(path: '/sheet/${sheet.id}', queryParameters: {'tab': '${t.gid}'}).toString(),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
