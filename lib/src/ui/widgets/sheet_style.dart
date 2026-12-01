import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Stable, distinct colours for categories and activity codes.
const _palette = [
  Color(0xFF5C6BC0), // indigo
  Color(0xFF26A69A), // teal
  Color(0xFFEF6C00), // orange
  Color(0xFFAB47BC), // purple
  Color(0xFF43A047), // green
  Color(0xFFE53935), // red
  Color(0xFF1E88E5), // blue
  Color(0xFFF9A825), // amber
  Color(0xFF8D6E63), // brown
  Color(0xFFEC407A), // pink
  Color(0xFF00ACC1), // cyan
  Color(0xFF7CB342), // light green
];

/// Colour for any label; the same text always gets the same colour.
Color colorFor(String key) {
  if (key.isEmpty) return Colors.grey;
  final n = int.tryParse(key);
  if (n != null) return _palette[n.abs() % _palette.length];
  var h = 0;
  for (final c in key.toLowerCase().codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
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
