import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the user wants to be reminded about, and when.
class ReminderPrefs {
  /// Reminders for loan EMIs, card bills and short-term loans.
  final bool dues;

  /// How many days before the due date to send the early reminder.
  /// 0 means only on the day.
  final int daysBefore;

  /// Time of day for due reminders (minutes after midnight).
  final int dueMinutes;

  /// A daily nudge to log spending in a connected sheet.
  final bool daily;
  final int dailyMinutes;

  /// On the 1st, a nudge to see last month's report.
  final bool monthly;

  /// A nudge at your usual gym time, on training days.
  final bool gym;
  final int gymMinutes;

  /// Day with no gym nudge (DateTime.monday … DateTime.sunday), or 0 for none.
  final int restDay;

  /// The evening before your streak would end, a warning.
  final bool streakAlert;

  /// Sunday evening, your week in the gym.
  final bool weekly;

  /// A morning note: what's due, today's workout.
  final bool briefing;
  final int briefingMinutes;

  const ReminderPrefs({
    this.dues = true,
    this.daysBefore = 1,
    this.dueMinutes = 9 * 60,
    this.daily = true,
    this.dailyMinutes = 21 * 60,
    this.monthly = true,
    this.gym = true,
    this.gymMinutes = 18 * 60,
    this.restDay = DateTime.sunday,
    this.streakAlert = true,
    this.weekly = true,
    this.briefing = true,
    this.briefingMinutes = 8 * 60,
  });

  ReminderPrefs copyWith({
    bool? dues,
    int? daysBefore,
    int? dueMinutes,
    bool? daily,
    int? dailyMinutes,
    bool? monthly,
    bool? gym,
    int? gymMinutes,
    int? restDay,
    bool? streakAlert,
    bool? weekly,
    bool? briefing,
    int? briefingMinutes,
  }) => ReminderPrefs(
    dues: dues ?? this.dues,
    daysBefore: daysBefore ?? this.daysBefore,
    dueMinutes: dueMinutes ?? this.dueMinutes,
    daily: daily ?? this.daily,
    dailyMinutes: dailyMinutes ?? this.dailyMinutes,
    monthly: monthly ?? this.monthly,
    gym: gym ?? this.gym,
    gymMinutes: gymMinutes ?? this.gymMinutes,
    restDay: restDay ?? this.restDay,
    streakAlert: streakAlert ?? this.streakAlert,
    weekly: weekly ?? this.weekly,
    briefing: briefing ?? this.briefing,
    briefingMinutes: briefingMinutes ?? this.briefingMinutes,
  );

  Map<String, dynamic> toJson() => {
    'dues': dues,
    'daysBefore': daysBefore,
    'dueMinutes': dueMinutes,
    'daily': daily,
    'dailyMinutes': dailyMinutes,
    'monthly': monthly,
    'gym': gym,
    'gymMinutes': gymMinutes,
    'restDay': restDay,
    'streakAlert': streakAlert,
    'weekly': weekly,
    'briefing': briefing,
    'briefingMinutes': briefingMinutes,
  };

  factory ReminderPrefs.fromJson(Map<String, dynamic> j) => ReminderPrefs(
    dues: j['dues'] as bool? ?? true,
    daysBefore: j['daysBefore'] as int? ?? 1,
    dueMinutes: j['dueMinutes'] as int? ?? 9 * 60,
    daily: j['daily'] as bool? ?? true,
    dailyMinutes: j['dailyMinutes'] as int? ?? 21 * 60,
    monthly: j['monthly'] as bool? ?? true,
    gym: j['gym'] as bool? ?? true,
    gymMinutes: j['gymMinutes'] as int? ?? 18 * 60,
    restDay: j['restDay'] as int? ?? DateTime.sunday,
    streakAlert: j['streakAlert'] as bool? ?? true,
    weekly: j['weekly'] as bool? ?? true,
    briefing: j['briefing'] as bool? ?? true,
    briefingMinutes: j['briefingMinutes'] as int? ?? 8 * 60,
  );
}

final reminderPrefsProvider = AsyncNotifierProvider<ReminderPrefsNotifier, ReminderPrefs>(ReminderPrefsNotifier.new);

class ReminderPrefsNotifier extends AsyncNotifier<ReminderPrefs> {
  static const _key = 'duetrack.reminders.v1';

  @override
  Future<ReminderPrefs> build() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    return raw == null ? const ReminderPrefs() : ReminderPrefs.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> change(ReminderPrefs Function(ReminderPrefs) edit) async {
    final next = edit(state.value ?? const ReminderPrefs());
    state = AsyncData(next);
    await (await SharedPreferences.getInstance()).setString(_key, jsonEncode(next.toJson()));
  }
}

/// The last day an entry was saved to a sheet from the app, so the daily
/// "log your spending" nudge can skip days you've already logged.
final lastLoggedProvider = NotifierProvider<LastLogged, DateTime?>(LastLogged.new);

class LastLogged extends Notifier<DateTime?> {
  static const _key = 'duetrack.lastLogged';

  @override
  DateTime? build() {
    SharedPreferences.getInstance().then((p) {
      final v = p.getString(_key);
      if (v != null) state = DateTime.tryParse(v);
    });
    return null;
  }

  Future<void> markToday() async {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    if (state == today) return;
    state = today;
    await (await SharedPreferences.getInstance()).setString(_key, today.toIso8601String());
  }
}
