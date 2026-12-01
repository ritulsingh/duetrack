import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'screens/accounts_screen.dart';
import 'screens/calendar_screen.dart';
import 'screens/due_screen.dart';
import 'screens/entry_screen.dart';
import 'screens/home_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sheet_row_screen.dart';
import 'screens/sheet_view_screen.dart';
import 'screens/sheets_screen.dart';

final router = GoRouter(
  initialLocation: '/',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => _Shell(shell: shell),
      branches: [
        StatefulShellBranch(routes: [GoRoute(path: '/', builder: (_, _) => const HomeScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/accounts', builder: (_, _) => const AccountsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/calendar', builder: (_, _) => const CalendarScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/sheets', builder: (_, _) => const SheetsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen())]),
      ],
    ),
    GoRoute(path: '/entry', builder: (_, _) => const EntryScreen()),
    GoRoute(path: '/account/:id', builder: (_, s) => AccountDetailScreen(id: s.pathParameters['id']!)),
    GoRoute(path: '/sheet/:id', builder: (_, s) => SheetViewScreen(id: s.pathParameters['id']!)),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.wallet_outlined), selectedIcon: Icon(Icons.wallet), label: 'Loans'),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Calendar'),
          NavigationDestination(icon: Icon(Icons.table_chart_outlined), selectedIcon: Icon(Icons.table_chart), label: 'Sheets'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}
