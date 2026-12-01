import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Stable, distinct colours for categories and activity codes.
const chartPalette = _palette;

const _palette = [
  Color(0xFF14B8A6), // teal (the brand)
  Color(0xFFF97066), // coral
  Color(0xFFF5B841), // amber
  Color(0xFF60A5FA), // sky
  Color(0xFFA78BFA), // lavender
  Color(0xFF84CC16), // lime
  Color(0xFFF472B6), // pink
  Color(0xFF22D3EE), // cyan
  Color(0xFFFB923C), // orange
  Color(0xFF94A3B8), // slate
  Color(0xFF4ADE80), // green
  Color(0xFFC084FC), // purple
];

/// Colour for any label; the same text always gets the same colour.
Color colorFor(String key) {
  if (key.isEmpty) return Colors.grey;
  final n = int.tryParse(key);
  if (n != null) return _palette[n.abs() % _palette.length];
  var h = 0;
  for (final c in key.toLowerCase().codeUnits) {
    h = (h * 198 + c) & 0x7fffffff;
  }
  return _palette[h % _palette.length];
}

/// "Today", "Yesterday", "Wed, 26 Nov" (adds the year when it differs).
String dayLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff == -1) return 'Tomorrow';
  return DateFormat(d.year == now.year ? 'EEE, d MMM' : 'EEE, d MMM yyyy').format(d);
}

/// "12a", "1a" … "11p" for hour headers like "12:00 am".
String shortHour(String header) {
  final m = RegExp(r'^(\d{1,2})(?::\d{2})?\s*([ap])\.?m?\.?$', caseSensitive: false).firstMatch(header.trim());
  if (m == null) return header;
  return '${m.group(1)}${m.group(2)!.toLowerCase()}';
}

/// Currency symbol used in a column's existing values, if any.
String currencyOf(Iterable<String> samples) {
  for (final s in samples.take(30)) {
    for (final sym in ['₹', r'$', '€', '£']) {
      if (s.contains(sym)) return sym;
    }
  }
  return '';
}

String formatAmount(double v, String symbol) {
  final f = NumberFormat.decimalPatternDigits(locale: 'en_IN', decimalDigits: v == v.roundToDouble() ? 0 : 2);
  return '$symbol${f.format(v)}';
}

/// An icon for common spending categories; null when nothing fits.
IconData? categoryIcon(String label) {
  final l = label.toLowerCase();
  const map = <String, IconData>{
    'food': Icons.restaurant,
    'grocer': Icons.local_grocery_store,
    'travel': Icons.directions_car,
    'transport': Icons.directions_car,
    'fuel': Icons.local_gas_station,
    'shop': Icons.shopping_bag,
    'bill': Icons.receipt_long,
    'rent': Icons.home,
    'emi': Icons.account_balance,
    'loan': Icons.account_balance,
    'entertain': Icons.movie,
    'health': Icons.local_hospital,
    'medic': Icons.local_hospital,
    'educat': Icons.school,
    'gift': Icons.card_giftcard,
    'invest': Icons.trending_up,
    'other': Icons.more_horiz,
  };
  for (final e in map.entries) {
    if (l.contains(e.key)) return e.value;
  }
  return null;
}
