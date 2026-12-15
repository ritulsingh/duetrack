import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/store.dart';
import '../notifications/reminder_prefs.dart';
import '../sheets/cashflow.dart';
import '../sheets/daily_log.dart';
import '../sheets/spend_log.dart';
import 'daily.dart';

/// "swiggy" → "Food": the category you last used for each description,
/// EMI rows left out. Read by the bank SMS alert (Android) to offer
/// "Save as Food".
Map<String, String> merchantCategories(List<({String desc, String cat})> history, {int max = 400}) {
  final out = <String, String>{};
  for (final h in history) {
    final k = h.desc.trim().toLowerCase();
    if (k.isEmpty || isEmiCategory(h.cat)) continue;
    out.remove(k); // keep the newest last, so it survives the cap
    out[k] = h.cat;
  }
  if (out.length <= max) return out;
  return Map.fromEntries(out.entries.skip(out.length - max));
}

String _money(double v) => NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0).format(v);

/// What the home-screen widget shows, as its text fields.
Map<String, String> widgetTexts({
  required CashFlow? flow,
  required ({String name, double amount, DateTime date})? nextEmi,
  required int streak,
  required DateTime now,
}) {
  final out = <String, String>{};
  if (flow == null) {
    out['safe_label'] = 'Safe to spend today';
    out['safe_value'] = 'Add salary';
    out['safe_sub'] = 'Set payday in DueTrack to see it';
  } else if (flow.free <= 0 && flow.spentToday <= 0) {
    out['safe_label'] = 'Till payday';
    out['safe_value'] = 'Money is tight';
    out['safe_sub'] = 'Payday ${DateFormat('d MMM').format(flow.end)}';
  } else {
    final s = safeToday(flow);
    out['safe_label'] = s.left < 0 ? 'Over today’s budget' : 'Safe to spend today';
    out['safe_value'] = _money(s.left.abs().floorToDouble());
    out['safe_sub'] = '${_money(s.spent)} spent of ${_money(s.daily.floorToDouble())}';
  }
  if (nextEmi == null) {
    out['emi_title'] = 'No EMI due';
    out['emi_sub'] = 'All paid up';
  } else {
    final today = DateTime(now.year, now.month, now.day);
    final days = DateTime(nextEmi.date.year, nextEmi.date.month, nextEmi.date.day).difference(today).inDays;
    final when = days < 0
        ? 'late'
        : days == 0
        ? 'today'
        : days == 1
        ? 'tomorrow'
        : DateFormat('d MMM').format(nextEmi.date);
    out['emi_title'] = '${_money(nextEmi.amount)} · $when';
    out['emi_sub'] = nextEmi.name;
  }
  out['streak_value'] = '$streak day${streak == 1 ? '' : 's'}';
  out['streak_sub'] = 'logging streak';
  return out;
}

/// The widget's Uri ("duetrack://quick-add") as an app route, or null for
/// a plain open.
String? widgetRoute(Uri? uri) => switch (uri?.host) {
  'quick-add' => '/quick-add',
  _ => null,
};

/// Opens Add expense when the widget's + started or resumed the app.
void listenForWidgetTaps(void Function(String route) open) {
  if (kIsWeb || !Platform.isAndroid) return;
  HomeWidget.widgetClicked.listen((uri) {
    final r = widgetRoute(uri);
    if (r != null) open(r);
  });
}

/// The route the widget launched the app with, once.
Future<String?> takeWidgetLaunchRoute() async {
  if (kIsWeb || !Platform.isAndroid) return null;
  try {
    return widgetRoute(await HomeWidget.initiallyLaunchedFromHomeWidget());
  } catch (_) {
    return null;
  }
}

/// Keeps what the phone itself shows (SMS alerts, the home-screen widget)
/// in step with the app. Watched once at the app root.
final deviceSyncProvider = FutureProvider<void>((ref) async {
  if (kIsWeb || !Platform.isAndroid) return;
  final flow = ref.watch(cashFlowProvider);
  final ledger = ref.watch(ledgerProvider).value;
  final noSpend = ref.watch(noSpendDaysProvider);
  final lastLogged = ref.watch(lastLoggedProvider);
  final log = await ref.watch(spendLogProvider.future).catchError((_) => null);
  final now = DateTime.now();
  if (log != null) {
    await (await SharedPreferences.getInstance()).setString(
      'duetrack.merchantCats',
      jsonEncode(merchantCategories(categoryHistory(log.table))),
    );
  }
  final days = log == null ? <String>{} : loggedDays(log.table);
  if (lastLogged != null) days.add(dayKey(lastLogged));
  final due = ledger?.openDues.where((d) => d.title != 'Paid before DueTrack').firstOrNull;
  final texts = widgetTexts(
    flow: flow,
    nextEmi: due == null || ledger == null
        ? null
        : (name: ledger.account(due.accountId)?.name ?? due.title, amount: ledger.remainingFor(due), date: due.dueDate),
    streak: logStreak(days, noSpend, now),
    now: now,
  );
  try {
    for (final e in texts.entries) {
      await HomeWidget.saveWidgetData<String>(e.key, e.value);
    }
    await HomeWidget.updateWidget(qualifiedAndroidName: 'com.ritul.duetrack.DueTrackWidget');
  } catch (e) {
    debugPrint('Home widget not updated: $e');
  }
});
