import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';

const brand = Color(0xFF0F766E); // deep teal from the logo
const brandAccent = Color(0xFF059669); // emerald, the other end of the gradient
const mint = Color(0xFF34D399);

/// Numbers that line up in columns and don't jump while counting.
const tabular = [FontFeature.tabularFigures()];

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: brand,
        brightness: brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
      ).copyWith(
        primary: dark ? const Color(0xFF5EEAD4) : brand,
        onPrimary: dark ? const Color(0xFF042F2E) : Colors.white,
        primaryContainer: dark ? const Color(0xFF134E4A) : const Color(0xFFCCFBF1),
        onPrimaryContainer: dark ? const Color(0xFFCCFBF1) : const Color(0xFF134E4A),
        secondary: dark ? mint : brandAccent,
        secondaryContainer: dark ? const Color(0xFF1C2927) : const Color(0xFFE2EEEB),
        onSecondaryContainer: dark ? const Color(0xFFD5E7E3) : const Color(0xFF1B3330),
        tertiary: dark ? const Color(0xFFFCA5A5) : const Color(0xFFE5484D),
        error: dark ? const Color(0xFFFF8A80) : const Color(0xFFE5484D),
        onSurface: dark ? const Color(0xFFE6EDEB) : const Color(0xFF14201E),
        onSurfaceVariant: dark ? const Color(0xFF94A3A0) : const Color(0xFF5B6B68),
        surface: dark ? const Color(0xFF0C1312) : const Color(0xFFF4F7F6),
        surfaceContainerLowest: dark ? const Color(0xFF080D0C) : Colors.white,
        surfaceContainerLow: dark ? const Color(0xFF141C1B) : Colors.white,
        surfaceContainer: dark ? const Color(0xFF18211F) : const Color(0xFFEEF3F2),
        surfaceContainerHigh: dark ? const Color(0xFF1F2927) : const Color(0xFFE5ECEA),
        surfaceContainerHighest: dark ? const Color(0xFF26302E) : const Color(0xFFDCE5E3),
        outlineVariant: dark ? const Color(0xFF2A3533) : const Color(0xFFDDE5E3),
      );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, brightness: brightness, fontFamily: 'Nunito');
  final text = base.textTheme.apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);
  final radius = BorderRadius.circular(20);
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: text.copyWith(
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.3),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.35),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Nunito',
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -.3,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? scheme.surfaceContainerHigh : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.primary, width: 1.6),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(color: scheme.outlineVariant),
      selectedColor: scheme.primaryContainer,
      labelStyle: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w500),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    bottomSheetTheme: const BottomSheetThemeData(showDragHandle: true),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      indicatorColor: scheme.primary.withValues(alpha: .16),
      surfaceTintColor: Colors.transparent,
      height: 68,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant,
        ),
      ),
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

/// Whole rupees; paise only for tiny amounts (like ₹0.40 left on an EMI).
String money(double v) =>
    v.abs() >= 10 || (v - v.roundToDouble()).abs() < 0.005 ? _inr.format(v.roundToDouble()) : _inrPrecise.format(v);
String shortDate(DateTime d) => DateFormat('d MMM yyyy').format(d);
String dayMonth(DateTime d) => DateFormat('d MMM').format(d);

IconData accountIcon(AccountType t) => switch (t) {
  AccountType.loan => Icons.account_balance_rounded,
  AccountType.creditCard => Icons.credit_card_rounded,
  AccountType.shortTerm => Icons.bolt_rounded,
};

({String label, Color color}) statusStyle(DueStatus s, ColorScheme c) => switch (s) {
  DueStatus.paid => (label: 'Paid', color: const Color(0xFF22A06B)),
  DueStatus.partPaid => (label: 'Part paid', color: Colors.amber.shade800),
  DueStatus.overdue => (label: 'Overdue', color: c.error),
  DueStatus.dueToday => (label: 'Due today', color: const Color(0xFFF4511E)),
  DueStatus.dueSoon => (label: 'Due soon', color: const Color(0xFFE8890C)),
  DueStatus.upcoming => (label: 'Upcoming', color: c.outline),
};
