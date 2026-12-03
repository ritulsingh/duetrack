import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/store.dart';
import '../sheets/sheets_store.dart';
import 'reminder_plan.dart';
import 'reminder_prefs.dart';

/// Wraps the phone's notification system: permissions, scheduling, taps.
class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Called with the route to open when a notification is tapped.
  void Function(String route)? onOpen;

  /// The route of the notification that launched the app, if any.
  String? launchRoute;

  static const _dueChannel = AndroidNotificationDetails(
    'dues',
    'Payment reminders',
    channelDescription: 'EMIs, card bills and loans that are coming due',
    importance: Importance.high,
    priority: Priority.high,
    icon: 'ic_notification',
    color: Color(0xFF0F766E),
  );
  static const _dailyChannel = AndroidNotificationDetails(
    'daily',
    'Daily log reminder',
    channelDescription: 'A daily nudge to log your spending',
    importance: Importance.defaultImportance,
    icon: 'ic_notification',
    color: Color(0xFF0F766E),
  );
  static const _ios = DarwinNotificationDetails(presentAlert: true, presentBanner: true, presentSound: true);

  Future<void> init() async {
    if (_ready || kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    tzdata.initializeTimeZones();
    try {
      final local = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(local.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        // Permission is asked for from Settings, not on first launch.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        final route = r.payload;
        if (route != null && route.isNotEmpty) onOpen?.call(route);
      },
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) launchRoute = launch!.notificationResponse?.payload;
    _ready = true;
  }

  /// Asks the user for permission to show notifications. Returns whether
  /// they're allowed.
  Future<bool> requestPermission() async {
    await init();
    if (Platform.isIOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
    }
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? true;
  }

  Future<bool> enabled() async {
    await init();
    if (Platform.isIOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      final p = await ios?.checkPermissions();
      return p?.isEnabled ?? false;
    }
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.areNotificationsEnabled() ?? false;
  }

  /// Replaces every scheduled reminder with [dues] plus the daily nudge.
  Future<int> schedule(
    List<PlannedReminder> dues, {
    int? dailyMinutes,
    String? dailyRoute,
    String? dailySheet,
    bool loggedToday = false,
    bool monthlyReport = false,
  }) async {
    await init();
    if (!_ready) return 0;
    await _plugin.cancelAllPendingNotifications();
    var id = 100;
    for (final r in dues) {
      await _plugin.zonedSchedule(
        id: id++,
        scheduledDate: tz.TZDateTime.from(r.at, tz.local),
        notificationDetails: const NotificationDetails(android: _dueChannel, iOS: _ios),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: r.title,
        body: r.body,
        payload: r.payload,
      );
    }
    var daily = 0;
    if (dailyMinutes != null) {
      // One nudge a day for the next two weeks (re-planned every time the app
      // opens), skipping today once something has been logged.
      final now = tz.TZDateTime.now(tz.local);
      for (var day = 0; day < 14; day++) {
        final at = tz.TZDateTime(tz.local, now.year, now.month, now.day + day, dailyMinutes ~/ 60, dailyMinutes % 60);
        if (!at.isAfter(now)) continue;
        if (day == 0 && loggedToday) continue;
        await _plugin.zonedSchedule(
          id: 2 + day,
          scheduledDate: at,
          notificationDetails: const NotificationDetails(android: _dailyChannel, iOS: _ios),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: "Log today's spending",
          body: dailySheet == null
              ? "You haven't logged anything today. Tap to add it."
              : "Nothing added to $dailySheet today yet. Tap to add it.",
          payload: dailyRoute ?? '/sheets',
        );
        daily++;
      }
    }
    if (monthlyReport) {
      // 10 AM on the 1st of next month, about the month that just ended.
      final now = tz.TZDateTime.now(tz.local);
      final at = tz.TZDateTime(tz.local, now.year, now.month + 1, 1, 10);
      final ended = DateTime(at.year, at.month - 1);
      final name = DateFormat('MMMM').format(ended);
      await _plugin.zonedSchedule(
        id: 3,
        scheduledDate: at,
        notificationDetails: const NotificationDetails(android: _dailyChannel, iOS: _ios),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Your $name report is ready',
        body: 'See where your money went in $name, and share it as a PDF.',
        payload: '/report?month=${DateFormat('yyyy-MM').format(ended)}',
      );
      daily++;
    }
    return dues.length + daily;
  }

  /// Shows a notification right away (only if notifications are allowed).
  Future<void> showNow({required int id, required String title, required String body, String? payload}) async {
    await init();
    if (!_ready || !await enabled()) return;
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(android: _dueChannel, iOS: _ios),
      payload: payload,
    );
  }

  Future<void> showTest() async {
    await init();
    await _plugin.show(
      id: 0,
      title: 'Reminders are on',
      body: "This is how DueTrack will remind you before a payment is due.",
      notificationDetails: const NotificationDetails(android: _dueChannel, iOS: _ios),
      payload: '/settings',
    );
  }

  Future<int> pendingCount() async {
    await init();
    return (await _plugin.pendingNotificationRequests()).length;
  }
}

/// Re-plans reminders whenever the ledger, the settings or the connected
/// sheets change. Watched once at the app root.
final reminderSyncProvider = FutureProvider<int>((ref) async {
  final ledger = await ref.watch(ledgerProvider.future);
  final prefs = await ref.watch(reminderPrefsProvider.future);
  final sheets = await ref.watch(connectedSheetsProvider.future);
  final logged = ref.watch(lastLoggedProvider);
  final n = DateTime.now();
  final svc = NotificationService.instance;
  if (!await svc.enabled()) return 0;
  final plan = planDueReminders(ledger, prefs, DateTime.now());
  final sheet = sheets.firstOrNull;
  return svc.schedule(
    plan,
    dailyMinutes: prefs.daily && sheets.isNotEmpty ? prefs.dailyMinutes : null,
    dailyRoute: sheet == null ? '/sheets' : '/quick-add',
    dailySheet: sheet?.title,
    loggedToday: logged == DateTime(n.year, n.month, n.day),
    monthlyReport: prefs.monthly,
  );
});
