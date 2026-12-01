import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../sheets/google_auth.dart';
import '../../sheets/sheets_store.dart';
import '../widgets/common.dart';
import '../widgets/tab_picker.dart';
import 'sheets.dart';

class SheetsScreen extends ConsumerWidget {
  const SheetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sheets = ref.watch(connectedSheetsProvider);
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Sheets')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => _connect(context, ref),
        icon: const Icon(Icons.add_link),
        label: const Text('Connect sheet'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
        const _AccountCard(),
        const SectionHeader('Your sheets'),
        ...sheets.when(
          loading: () => [const Center(child: CircularProgressIndicator())],
          error: (e, _) => [Text('$e')],
          data: (list) => list.isEmpty
              ? [
                  const EmptyState(
                    icon: Icons.table_chart_outlined,
                    title: 'No sheets connected',
                    message: 'Paste a Google Sheets link to view its tabs and add or edit rows from your phone.',
                  ),
                ]
              : [
                  for (final s in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                          leading: CircleAvatar(
                            backgroundColor: Colors.green.shade100,
                            child: Icon(Icons.grid_on_rounded, color: Colors.green.shade800),
                          ),
                          title: Text(s.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            s.tabs == null ? 'All tabs' : '${s.tabs!.length} tab${s.tabs!.length == 1 ? '' : 's'} shown',
                            style: TextStyle(color: c.onSurfaceVariant),
                          ),
                          onTap: () => context.push('/sheet/${s.id}'),
                          trailing: IconButton(
                            tooltip: 'Disconnect',
                            icon: const Icon(Icons.link_off),
                            onPressed: () async {
                              final ok = await confirm(context,
                                  title: 'Disconnect ${s.title}?',
                                  message: 'The sheet itself is not changed. You can connect it again any time.',
                                  action: 'Disconnect');
                              if (ok) await ref.read(connectedSheetsProvider.notifier).remove(s.id);
                            },
                          ),
                        ),
                      ),
                    ),
                ],
        ),
      ]),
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
          decoration: const InputDecoration(labelText: 'Google Sheets link', hintText: 'https://docs.google.com/spreadsheets/d/…'),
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
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

class _AccountCard extends ConsumerWidget {
  const _AccountCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(googleAuthProvider);
    final c = Theme.of(context).colorScheme;
    final a = auth.profile;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(
              backgroundColor: c.primaryContainer,
              backgroundImage: a?.photoUrl != null ? NetworkImage(a!.photoUrl!) : null,
              child: a?.photoUrl == null ? Icon(Icons.person_outline, color: c.onPrimaryContainer) : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a?.name ?? (a != null ? a.email : 'Not signed in'), style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  a != null ? 'Read and edit sheets you have access to' : 'Link-shared sheets open read-only',
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                ),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          if (!auth.configured)
            Text(
              'Google sign-in is not set up in this build yet (see GOOGLE_SHEETS_SETUP.md).',
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
            )
          else if (a == null)
            FilledButton.icon(
              onPressed: () => ref.read(googleAuthProvider.notifier).signIn(),
              icon: const Icon(Icons.login),
              label: const Text('Sign in with Google'),
            )
          else
            OutlinedButton(onPressed: () => ref.read(googleAuthProvider.notifier).signOut(), child: const Text('Sign out')),
          if (auth.error != null) ...[
            const SizedBox(height: 8),
            Text(auth.error!, style: TextStyle(color: c.error, fontSize: 13)),
          ],
        ]),
      ),
    );
  }
}
