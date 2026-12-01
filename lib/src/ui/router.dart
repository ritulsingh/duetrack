import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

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
        StatefulShellBranch(routes: [GoRoute(path: '/calendar', builder: (_, _) => const CalendarScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/sheets', builder: (_, _) => const SheetsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen())]),
      ],
    ),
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
    (Icons.calendar_month_outlined, Icons.calendar_month_rounded, 'Calendar'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'Sheets'),
    (Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true, // content scrolls under the floating bar
      body: shell,
      bottomNavigationBar: _GlassBar(
        index: shell.currentIndex,
        onTap: (i) {
          HapticFeedback.selectionClick();
          shell.goBranch(i, initialLocation: i == shell.currentIndex);
        },
      ),
    );
  }
}

/// A floating, frosted tab bar. The selected tab grows into a pill with its
/// label; the others show just their icon.
class _GlassBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const _GlassBar({required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            height: 66,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: (dark ? const Color(0xFF1C1D27) : Colors.white).withValues(alpha: dark ? .72 : .8),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: (dark ? Colors.white : Colors.black).withValues(alpha: .08)),
            ),
            child: Row(children: [
              for (var i = 0; i < _Shell._items.length; i++)
                Expanded(
                  flex: i == index ? 2 : 1,
                  child: _BarItem(
                    icon: i == index ? _Shell._items[i].$2 : _Shell._items[i].$1,
                    label: _Shell._items[i].$3,
                    selected: i == index,
                    color: c.primary,
                    idle: c.onSurfaceVariant,
                    onTap: () => onTap(i),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final Color color, idle;
  final VoidCallback onTap;
  const _BarItem({required this.icon, required this.label, required this.selected, required this.color, required this.idle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(horizontal: selected ? 14 : 8, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? color.withValues(alpha: .16) : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AnimatedScale(
                scale: selected ? 1.1 : 1,
                duration: const Duration(milliseconds: 280),
                child: Icon(icon, color: selected ? color : idle, size: 24),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                child: selected
                    ? Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Text(label, maxLines: 1, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13)),
                      )
                    : const SizedBox.shrink(),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
