import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../sheets/google_auth.dart';
import '../../sheets/spend_log.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

/// Opens the "new expense" form of your spending log in one step.
class QuickAddScreen extends ConsumerStatefulWidget {
  const QuickAddScreen({super.key});

  @override
  ConsumerState<QuickAddScreen> createState() => _QuickAddScreenState();
}

class _QuickAddScreenState extends ConsumerState<QuickAddScreen> {
  String? _problem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _go());
  }

  Future<void> _go() async {
    if (!ref.read(googleAuthProvider).signedIn) {
      setState(() => _problem = 'Sign in with Google to add expenses to your sheet.');
      return;
    }
    try {
      final t = await findSpendLog(ref);
      if (!mounted) return;
      if (t == null) {
        setState(() => _problem = 'No spending log found. Connect a sheet with a date and an amount column, like SpendyLog.');
        return;
      }
      context.pushReplacement(Uri(
        path: '/sheet/${t.sheetId}/row',
        queryParameters: {'tab': t.tab.title, 'gid': '${t.tab.gid}'},
      ).toString());
    } catch (e) {
      if (mounted) setState(() => _problem = 'Could not open your sheet: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add expense')),
      body: _problem == null
          ? const SkeletonList(rows: 5, header: false)
          : Column(children: [
              EmptyState(icon: Icons.receipt_long_outlined, title: 'Can\'t add yet', message: _problem),
              FilledButton(onPressed: () => context.go('/sheets'), child: const Text('Open Sheets')),
            ]),
    );
  }
}
