import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../daily/daily.dart';
import '../data/store.dart';
import '../diary/diary.dart';
import '../gym/gym_reminders.dart';
import '../sheets/daily_log.dart';
import '../sheets/sheets_store.dart';
import '../sheets/spend_log.dart';
import '../sheets/spoken.dart';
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

  /// Called when "Spent nothing" was tapped, so the app can refresh.
  void Function()? onNoSpend;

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
  static const _gymChannel = AndroidNotificationDetails(
    'gym',
    'Gym reminders',
    channelDescription: 'Gym time, streak warnings and your weekly summary',
    importance: Importance.defaultImportance,
    icon: 'ic_notification',
    color: Color(0xFF0F766E),
  );
  static const _ios = DarwinNotificationDetails(presentAlert: true, presentBanner: true, presentSound: true);

  /// The evening "log today's spending" nudge: reply with what you spent,
  /// or say you spent nothing, right from the notification.
  static const _dailyLog = NotificationDetails(
    android: AndroidNotificationDetails(
      'daily',
      'Daily log reminder',
      channelDescription: 'A daily nudge to log your spending',
      importance: Importance.defaultImportance,
      icon: 'ic_notification',
      color: Color(0xFF0F766E),
      actions: [
        AndroidNotificationAction(
          logAction,
          'Log it',
          showsUserInterface: true,
          inputs: [AndroidNotificationActionInput(label: 'e.g. 120 chai')],
        ),
        AndroidNotificationAction(noSpendAction, 'Spent nothing'),
      ],
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBanner: true,
      presentSound: true,
      categoryIdentifier: _dailyCategory,
    ),
  );
  static const logAction = 'log', noSpendAction = 'none', _dailyCategory = 'daily_log';

  /// Id of the late "still nothing logged" nudge on [d]'s date. Unique
  /// within the two weeks that are planned at a time.
  static int lateId(DateTime d) => 1000 + d.day;

  /// Where to go for a tapped notification: a reply like "120 chai" opens
  /// Add expense filled in (and saves it); otherwise the notification's page.
  static String? routeFor(NotificationResponse r) {
    if (r.actionId == logAction) {
      final text = r.input?.trim() ?? '';
      if (text.isEmpty) return '/today';
      final s = parseSpoken(text);
      return Uri(
        path: '/quick-add',
        queryParameters: {
          if (s.amount != null) 'amount': '${s.amount}',
          if (s.description.isNotEmpty) 'desc': s.description,
          if (s.date != null) 'date': s.date!.toIso8601String(),
          if (s.amount != null) 'auto': '1',
        },
      ).toString();
    }
    final p = r.payload;
    return p == null || p.isEmpty ? null : p;
  }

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
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('ic_notification'),
        // Permission is asked for from Settings, not on first launch.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [
            DarwinNotificationCategory(
              _dailyCategory,
              actions: [
                DarwinNotificationAction.text(
                  logAction,
                  'Log it',
                  buttonTitle: 'Add',
                  placeholder: 'e.g. 120 chai',
                  options: {DarwinNotificationActionOption.foreground},
                ),
                DarwinNotificationAction.plain(noSpendAction, 'Spent nothing'),
              ],
            ),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: (r) async {
        if (r.actionId == noSpendAction) {
          await saveNoSpendDay(DateTime.now());
          onNoSpend?.call();
          return;
        }
        final route = routeFor(r);
        if (route != null) onOpen?.call(route);
      },
      onDidReceiveBackgroundNotificationResponse: notificationBackground,
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final r = launch?.notificationResponse;
    if ((launch?.didNotificationLaunchApp ?? false) && r != null && r.actionId != noSpendAction) {
      launchRoute = routeFor(r);
    }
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
    int streak = 0,
    bool monthlyReport = false,
    List<PlannedReminder> gym = const [],
    List<PlannedReminder> briefings = const [],
    DateTime? wrappedAt,
    PlannedReminder? summary,
    List<PlannedReminder> extra = const [],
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
      // Two nudges a day for the next two weeks (re-planned every time the
      // app opens and whenever something is logged): at the chosen time, and
      // a last one 90 minutes later. Today's are skipped once it's logged.
      final now = tz.TZDateTime.now(tz.local);
      final lateMinutes = (dailyMinutes + 90).clamp(0, 23 * 60 + 30);
      for (var day = 0; day < 14; day++) {
        if (day == 0 && loggedToday) continue;
        final at = tz.TZDateTime(tz.local, now.year, now.month, now.day + day, dailyMinutes ~/ 60, dailyMinutes % 60);
        final late = tz.TZDateTime(tz.local, at.year, at.month, at.day, lateMinutes ~/ 60, lateMinutes % 60);
        // The streak is only known for today; later days get the plain text.
        final keep = day == 0 && streak >= 2;
        if (at.isAfter(now)) {
          await _plugin.zonedSchedule(
            id: 2 + day,
            scheduledDate: at,
            notificationDetails: _dailyLog,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: keep ? "Keep your $streak-day streak 🔥" : "What did you spend today?",
            body: "Reply with what you spent, like \"120 chai\", or tap Spent nothing.",
            payload: dailyRoute ?? '/sheets',
          );
          daily++;
        }
        if (late.isAfter(now) && late.isAfter(at)) {
          await _plugin.zonedSchedule(
            id: lateId(late),
            scheduledDate: late,
            notificationDetails: _dailyLog,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: keep ? 'Your $streak-day streak ends tonight' : 'Still nothing logged today',
            body: dailySheet == null
                ? 'Takes 10 seconds: reply with what you spent, or tap Spent nothing.'
                : 'Add today to $dailySheet: reply with what you spent, or tap Spent nothing.',
            payload: dailyRoute ?? '/sheets',
          );
          daily++;
        }
      }
    }
    if (monthlyReport) {
      // 10 AM on the 1st of next month, about the month that just ended.
      final now = tz.TZDateTime.now(tz.local);
      final at = tz.TZDateTime(tz.local, now.year, now.month + 1, 1, 10);
      final ended = DateTime(at.year, at.month - 1);
      final name = DateFormat('MMMM').format(ended);
      await _plugin.zonedSchedule(
        id: 20,
        scheduledDate: at,
        notificationDetails: const NotificationDetails(android: _dailyChannel, iOS: _ios),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Your $name report is ready',
        body: 'See where your money went in $name, and share it as a PDF.',
        payload: '/report?month=${DateFormat('yyyy-MM').format(ended)}',
      );
      daily++;
    }
    var gymId = 40;
    for (final r in gym) {
      await _plugin.zonedSchedule(
        id: gymId++,
        scheduledDate: tz.TZDateTime.from(r.at, tz.local),
        notificationDetails: const NotificationDetails(android: _gymChannel, iOS: _ios),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: r.title,
        body: r.body,
        payload: r.payload,
      );
    }
    // Morning briefings: ids 30–36.
    var briefId = 30;
    for (final r in briefings.take(7)) {
      await _plugin.zonedSchedule(
        id: briefId++,
        scheduledDate: tz.TZDateTime.from(r.at, tz.local),
        notificationDetails: const NotificationDetails(android: _dailyChannel, iOS: _ios),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: r.title,
        body: r.body,
        payload: r.payload,
      );
    }
    if (wrappedAt != null) {
      await _plugin.zonedSchedule(
        id: 21,
        scheduledDate: tz.TZDateTime.from(wrappedAt, tz.local),
        notificationDetails: const NotificationDetails(android: _dailyChannel, iOS: _ios),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Your ${wrappedAt.year} wrapped is ready 🎁',
        body: 'Money, loans, gym: your year in a few cards. Tap to see it and share it.',
        payload: '/wrapped?year=${wrappedAt.year}',
      );
    }
    if (summary != null) {
      await _plugin.zonedSchedule(
        id: 22,
        scheduledDate: tz.TZDateTime.from(summary.at, tz.local),
        notificationDetails: const NotificationDetails(android: _dailyChannel, iOS: _ios),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: summary.title,
        body: summary.body,
        payload: summary.payload,
      );
    }
    // Subscriptions, the Sunday review and the like: ids 60–89.
    var extraId = 60;
    for (final r in extra.take(30)) {
      await _plugin.zonedSchedule(
        id: extraId++,
        scheduledDate: tz.TZDateTime.from(r.at, tz.local),
        notificationDetails: const NotificationDetails(android: _dueChannel, iOS: _ios),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: r.title,
        body: r.body,
        payload: r.payload,
      );
    }
    return dues.length + daily + gym.length + briefings.length + (summary == null ? 0 : 1) + extra.length.clamp(0, 30);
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
  final noSpend = ref.watch(noSpendDaysProvider);
  final n = DateTime.now();
  // Days with an entry in the sheet count too (added there by hand, say).
  final log = sheets.isEmpty ? null : await ref.watch(spendLogProvider.future).catchError((_) => null);
  final days = log == null ? <String>{} : loggedDays(log.table);
  if (logged != null) days.add(dayKey(logged));
  final today = dayKey(n);
  final flow = ref.watch(cashFlowProvider);
  final extra = ref.watch(extraRemindersProvider);
  final svc = NotificationService.instance;
  if (!await svc.enabled()) return 0;
  final loggedToday = days.contains(today) || noSpend.contains(today);
  final plan = planDueReminders(ledger, prefs, DateTime.now());
  final sheet = sheets.firstOrNull;
  return svc.schedule(
    plan,
    dailyMinutes: prefs.daily && sheets.isNotEmpty ? prefs.dailyMinutes : null,
    dailyRoute: sheet == null ? '/sheets' : '/today',
    dailySheet: sheet?.title,
    loggedToday: loggedToday,
    streak: logStreak(days, noSpend, n),
    monthlyReport: prefs.monthly,
    // The Sunday review covers the gym week too, so skip the gym-only one.
    gym: planGymReminders(ledger, prefs, n).where((r) => r.payload != '/gym/week').toList(),
    briefings: planBriefings(ledger, prefs, n, money: (day) => safeLine(flow, day, n)),
    summary: prefs.daily && loggedToday ? nightSummary(flow, n, prefs.dailyMinutes) : null,
    extra: extra,
    // 31 December, 10 AM: the year in review.
    wrappedAt: prefs.monthly && DateTime(n.year, 12, 31, 10).isAfter(n) ? DateTime(n.year, 12, 31, 10) : null,
  );
});

/// "Spent nothing" tapped while the app wasn't open: remember the day and
/// drop tonight's last nudge. Runs in its own isolate.
@pragma('vm:entry-point')
Future<void> notificationBackground(NotificationResponse r) async {
  if (r.actionId != NotificationService.noSpendAction) return;
  DartPluginRegistrant.ensureInitialized();
  final now = DateTime.now();
  await saveNoSpendDay(now);
  try {
    await FlutterLocalNotificationsPlugin().cancel(id: NotificationService.lateId(now));
  } catch (_) {
    // It's re-planned the next time the app opens anyway.
  }
}
