import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';

const _seed = Color(0xFF3D5AFE);

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: _seed, brightness: brightness);
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, brightness: brightness);
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -.5, color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: .5),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.primaryContainer,
    ),
  );
}

// ---------- theme mode preference ----------

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _key = 'duetrack.themeMode';

  @override
  ThemeMode build() {
    SharedPreferences.getInstance().then((p) {
      final v = p.getString(_key);
      if (v != null) state = ThemeMode.values.byName(v);
    });
    return ThemeMode.system;
  }

  Future<void> set(ThemeMode mode) async {
    state = mode;
    (await SharedPreferences.getInstance()).setString(_key, mode.name);
  }
}

// ---------- formatting ----------

final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final _inrPrecise = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

String money(double v) => (v - v.roundToDouble()).abs() < 0.005 ? _inr.format(v) : _inrPrecise.format(v);
String shortDate(DateTime d) => DateFormat('d MMM yyyy').format(d);
String dayMonth(DateTime d) => DateFormat('d MMM').format(d);

IconData accountIcon(AccountType t) => switch (t) {
      AccountType.loan => Icons.account_balance_rounded,
      AccountType.creditCard => Icons.credit_card_rounded,
      AccountType.shortTerm => Icons.bolt_rounded,
    };

({String label, Color color}) statusStyle(DueStatus s, ColorScheme c) => switch (s) {
      DueStatus.paid => (label: 'Paid', color: Colors.green.shade600),
      DueStatus.partPaid => (label: 'Part paid', color: Colors.amber.shade800),
      DueStatus.overdue => (label: 'Overdue', color: c.error),
      DueStatus.dueToday => (label: 'Due today', color: Colors.deepOrange),
      DueStatus.dueSoon => (label: 'Due soon', color: Colors.orange.shade700),
      DueStatus.upcoming => (label: 'Upcoming', color: c.outline),
    };
