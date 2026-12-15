import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../sheets/spend_log.dart';
import 'bank_sms.dart';

const _channel = MethodChannel('duetrack/sms');

/// Reading SMS is only possible on Android.
bool get smsSupported => !kIsWeb && Platform.isAndroid;

typedef SmsSettings = ({bool on, int since, Set<String> handled});

/// Whether bank SMS are read, from when, and which payments were already
/// added or ignored. Null while loading.
final smsSettingsProvider = NotifierProvider<SmsSettingsNotifier, SmsSettings?>(SmsSettingsNotifier.new);

class SmsSettingsNotifier extends Notifier<SmsSettings?> {
  static const _onKey = 'duetrack.sms.on', _sinceKey = 'duetrack.sms.since', _doneKey = 'duetrack.sms.handled';

  @override
  SmsSettings? build() {
    SharedPreferences.getInstance().then((p) async {
      final on = (p.getBool(_onKey) ?? false) && smsSupported && await _granted();
      state = (on: on, since: p.getInt(_sinceKey) ?? 0, handled: (p.getStringList(_doneKey) ?? const []).toSet());
      // Turned on before instant alerts existed: ask once for the extra
      // permission they need.
      const askedKey = 'duetrack.sms.alertsAsked';
      if (on && !(p.getBool(askedKey) ?? false) && !(await _channel.invokeMethod<bool>('hasAlerts') ?? false)) {
        await p.setBool(askedKey, true);
        await _channel.invokeMethod<bool>('requestPermission');
      }
    });
    return null;
  }

  static Future<bool> _granted() async => await _channel.invokeMethod<bool>('hasPermission') ?? false;

  /// Asks Android for permission, then starts with payments from the last
  /// three days. Returns false if permission was refused.
  Future<bool> turnOn() async {
    if (!smsSupported) return false;
    final ok = await _channel.invokeMethod<bool>('requestPermission') ?? false;
    if (!ok) return false;
    final since = DateTime.now().subtract(const Duration(days: 3)).millisecondsSinceEpoch;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_onKey, true);
    if (state?.since == null || state!.since == 0) await p.setInt(_sinceKey, since);
    state = (on: true, since: p.getInt(_sinceKey)!, handled: state?.handled ?? {});
    return true;
  }

  Future<void> turnOff() async {
    await (await SharedPreferences.getInstance()).setBool(_onKey, false);
    state = (on: false, since: state?.since ?? 0, handled: state?.handled ?? {});
  }

  /// Added to the sheet or ignored: don't suggest again.
  Future<void> handle(Iterable<String> ids) async {
    final s = state;
    if (s == null) return;
    // Keep the list from growing forever.
    final handled = {...s.handled, ...ids}.toList();
    final trimmed = handled.length > 600 ? handled.sublist(handled.length - 600) : handled;
    state = (on: s.on, since: s.since, handled: trimmed.toSet());
    await (await SharedPreferences.getInstance()).setStringList(_doneKey, trimmed);
  }
}

/// New payments from bank SMS that aren't in the spending sheet yet,
/// newest first. Read again whenever the app comes back to the front.
final smsTxnsProvider = FutureProvider<List<BankTxn>>((ref) async {
  final s = ref.watch(smsSettingsProvider);
  if (!smsSupported || s == null || !s.on) return const [];
  final life = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(life.dispose);

  final raw = await _channel.invokeListMethod<Map>('inbox', {'since': s.since}) ?? const [];
  final log = await ref.watch(spendLogProvider.future).catchError((_) => null);
  // Already in the sheet: same day and same amount.
  final logged = <String>{};
  if (log != null) {
    for (final r in log.table.rows) {
      final d = log.table.dateOf(r), a = log.table.amountOf(r);
      if (d != null && a != null) logged.add('${d.year}-${d.month}-${d.day}_${a.toStringAsFixed(2)}');
    }
  }
  final seen = <String>{};
  final out = <BankTxn>[];
  for (final m in raw) {
    final t = parseBankSms(
      m['address'] as String? ?? '',
      m['body'] as String? ?? '',
      DateTime.fromMillisecondsSinceEpoch((m['date'] as num).toInt()),
    );
    if (t == null || s.handled.contains(t.id) || !seen.add(t.id)) continue;
    if (logged.contains('${t.date.year}-${t.date.month}-${t.date.day}_${t.amount.toStringAsFixed(2)}')) continue;
    out.add(t);
  }
  out.sort((a, b) => b.date.compareTo(a.date));
  return out;
});

/// Add expense, filled in from a bank SMS (from its notification).
String routeForSms(Map<Object?, Object?> m) {
  final t = parseBankSms(
    m['address'] as String? ?? '',
    m['body'] as String? ?? '',
    DateTime.fromMillisecondsSinceEpoch((m['date'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch),
  );
  if (t == null) return '/sms';
  return Uri(
    path: '/quick-add',
    queryParameters: {
      'amount': '${t.amount}',
      if (t.merchant.isNotEmpty) 'desc': t.merchant,
      'date': t.date.toIso8601String(),
      'smsId': t.id,
      'smsFrom': t.sender,
      'smsBody': t.body,
      // "Save as Food" on the alert: save straight away.
      if (m['save'] == true) 'auto': '1',
    },
  ).toString();
}

/// Opens [open] with the payment whenever a bank SMS alert is tapped while
/// the app is running.
void listenForSmsTaps(void Function(String route) open) {
  if (!smsSupported) return;
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'smsTapped' && call.arguments is Map) open(routeForSms(call.arguments as Map));
  });
}

/// The bank SMS alert that launched the app, if any.
Future<String?> takeLaunchSmsRoute() async {
  if (!smsSupported) return null;
  try {
    final m = await _channel.invokeMapMethod<Object?, Object?>('takePendingSms');
    return m == null ? null : routeForSms(m);
  } catch (_) {
    return null;
  }
}
