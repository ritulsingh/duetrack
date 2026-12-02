import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'screens/spending_screen.dart';
import 'screens/accounts_screen.dart';
import 'screens/calendar_screen.dart';
import 'screens/due_screen.dart';
import 'screens/entry_screen.dart';
import 'screens/home_screen.dart';
import 'screens/quick_add_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sheet_row_screen.dart';
import 'screens/sheet_view_screen.dart';
import 'screens/sheets_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/welcome_screen.dart';

final router = GoRouter(
  initialLocation: '/splash',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => _Shell(shell: shell),
      branches: [
        StatefulShellBranch(routes: [GoRoute(path: '/', builder: (_, _) => const HomeScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/accounts', builder: (_, _) => const AccountsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/sheets', builder: (_, _) => const SheetsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen())]),
      ],
    ),
    GoRoute(path: '/calendar', builder: (_, _) => const CalendarScreen()),
    GoRoute(path: '/spending', builder: (_, _) => const SpendingScreen()),
    GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
    GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
    GoRoute(path: '/quick-add', builder: (_, _) => const QuickAddScreen()),
    GoRoute(path: '/entry', builder: (_, _) => const EntryScreen()),
    GoRoute(path: '/account/:id', builder: (_, s) => AccountDetailScreen(id: s.pathParameters['id']!)),
    GoRoute(
      path: '/sheet/:id',
      builder: (_, s) => SheetViewScreen(id: s.pathParameters['id']!, initialTab: int.tryParse(s.uri.queryParameters['tab'] ?? '')),
    ),
    GoRoute(
      path: '/sheet/:id/row',
      builder: (_, s) => SheetRowScreen(
        id: s.pathParameters['id']!,
        tab: s.uri.queryParameters['tab'] ?? '',
        gid: int.tryParse(s.uri.queryParameters['gid'] ?? '') ?? 0,
        row: int.tryParse(s.uri.queryParameters['row'] ?? ''),
      ),
    ),
    GoRoute(path: '/due/:id', builder: (_, s) => DueScreen(id: s.pathParameters['id']!)),
  ],
);

class _Shell extends StatelessWidget {
  final StatefulNavigationShell shell;
  const _Shell({required this.shell});

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded, 'Loans'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'Sheets'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: shell,
      bottomNavigationBar: _TabBar(
        index: shell.currentIndex,
        onTap: (i) {
          HapticFeedback.selectionClick();
          shell.goBranch(i, initialLocation: i == shell.currentIndex);
        },
        onAdd: () => showAddMenu(context),
      ),
    );
  }
}

/// The centre + menu: the two things you add most.
Future<void> showAddMenu(BuildContext context) {
  HapticFeedback.lightImpact();
  return showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    builder: (c) {
      final cs = Theme.of(c).colorScheme;
      Widget item(IconData icon, String title, String sub, String route) => ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
            leading: CircleAvatar(
              radius: 22,
              backgroundColor: cs.primary.withValues(alpha: .12),
              child: Icon(icon, color: cs.primary),
            ),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(sub),
            onTap: () {
              Navigator.pop(c);
              router.push(route);
            },
          );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            item(Icons.receipt_long_outlined, 'Expense', 'Add to your spending sheet', '/quick-add'),
            item(Icons.account_balance_outlined, 'Loan or card', 'Track an EMI, card bill or short loan', '/entry'),
          ]),
        ),
      );
    },
  );
}

/// Floating bar: four labelled tabs with a round + in the middle.
class _TabBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onAdd;
  const _TabBar({required this.index, required this.onTap, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget tab(int i) {
      final selected = i == index;
      final it = _Shell._items[i];
      final color = selected ? c.primary : c.onSurfaceVariant;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: it.$3,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onTap(i),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedScale(
                scale: selected ? 1.08 : 1,
                duration: const Duration(milliseconds: 220),
                child: Icon(selected ? it.$2 : it.$1, color: color, size: 24),
              ),
              const SizedBox(height: 3),
              Text(it.$3,
                  style: TextStyle(fontSize: 11, color: color, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
            ]),
          ),
        ),
      );
    }

    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            height: 66,
            decoration: BoxDecoration(
              color: (dark ? const Color(0xFF172120) : Colors.white).withValues(alpha: .88),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: c.outlineVariant.withValues(alpha: .5)),
            ),
            child: Row(children: [
              tab(0),
              tab(1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Semantics(
                  button: true,
                  label: 'Add',
                  child: GestureDetector(
                    onTap: onAdd,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(16)),
                      child: Icon(Icons.add_rounded, color: c.onPrimary, size: 28),
                    ),
                  ),
                ),
              ),
              tab(2),
              tab(3),
            ]),
          ),
        ),
      ),
    );
  }
}
