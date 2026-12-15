import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../notifications/notification_service.dart';
import '../../notifications/reminder_prefs.dart';
import '../../sheets/sheets_store.dart';

/// Settings card for payment reminders and the daily log nudge.
class ReminderSettings extends ConsumerStatefulWidget {
  const ReminderSettings({super.key});

  @override
  ConsumerState<ReminderSettings> createState() => _ReminderSettingsState();
}

class _ReminderSettingsState extends ConsumerState<ReminderSettings> with WidgetsBindingObserver {
  bool? _allowed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Re-check when coming back from the phone's settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final ok = await NotificationService.instance.enabled();
    if (mounted) setState(() => _allowed = ok);
  }

  Future<void> _allow() async {
    final ok = await NotificationService.instance.requestPermission();
    if (!mounted) return;
    setState(() => _allowed = ok);
    if (ok) {
      ref.invalidate(reminderSyncProvider);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notifications are off for DueTrack. Turn them on in your phone settings.')),
      );
    }
  }

  Future<void> _edit(ReminderPrefs Function(ReminderPrefs) f) async {
    await ref.read(reminderPrefsProvider.notifier).change(f);
    if (_allowed != true) await _allow();
  }

  Future<int?> _pickTime(int minutes) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    return t == null ? null : t.hour * 60 + t.minute;
  }

  String _fmt(int minutes) => TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60).format(context);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final prefs = ref.watch(reminderPrefsProvider).value ?? const ReminderPrefs();
    final scheduled = ref.watch(reminderSyncProvider).value;
    final hasSheet = ref.watch(connectedSheetsProvider).value?.isNotEmpty ?? false;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_allowed == false)
              Container(
                margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: c.errorContainer, borderRadius: BorderRadius.circular(14)),
                child: Row(
                  children: [
                    Icon(Icons.notifications_off_outlined, color: c.onErrorContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Notifications are off',
                        style: TextStyle(color: c.onErrorContainer, fontWeight: FontWeight.w600),
                      ),
                    ),
                    TextButton(onPressed: _allow, child: const Text('Allow')),
                  ],
                ),
              ),
            SwitchListTile(
              secondary: const Icon(Icons.event_available_outlined),
              title: const Text('Payment reminders'),
              subtitle: const Text('EMIs, card bills and loans'),
              value: prefs.dues,
              onChanged: (v) => _edit((p) => p.copyWith(dues: v)),
            ),
            if (prefs.dues) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 0, label: Text('On the day')),
                    ButtonSegment(value: 1, label: Text('1 day before')),
                    ButtonSegment(value: 3, label: Text('3 days before')),
                  ],
                  selected: {prefs.daysBefore},
                  onSelectionChanged: (s) => _edit((p) => p.copyWith(daysBefore: s.first)),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.schedule),
                title: const Text('Reminder time'),
                trailing: Text(
                  _fmt(prefs.dueMinutes),
                  style: TextStyle(color: c.primary, fontWeight: FontWeight.w700),
                ),
                onTap: () async {
                  final m = await _pickTime(prefs.dueMinutes);
                  if (m != null) await _edit((p) => p.copyWith(dueMinutes: m));
                },
              ),
            ],
            const Divider(indent: 16, endIndent: 16),
            SwitchListTile(
              secondary: const Icon(Icons.edit_note),
              title: const Text('Daily spending reminder'),
              subtitle: Text(
                hasSheet
                    ? 'Reply to it with what you spent, or tap Spent nothing. A second nudge comes 90 minutes later if you forget'
                    : 'Starts once you connect or create a spending sheet',
              ),
              value: prefs.daily,
              onChanged: (v) => _edit((p) => p.copyWith(daily: v)),
            ),
            if (prefs.daily)
              ListTile(
                leading: const Icon(Icons.nightlight_outlined),
                title: const Text('Remind me at'),
                trailing: Text(
                  _fmt(prefs.dailyMinutes),
                  style: TextStyle(color: c.primary, fontWeight: FontWeight.w700),
                ),
                onTap: () async {
                  final m = await _pickTime(prefs.dailyMinutes);
                  if (m != null) await _edit((p) => p.copyWith(dailyMinutes: m));
                },
              ),
            SwitchListTile(
              secondary: const Icon(Icons.wb_sunny_outlined),
              title: const Text('Morning briefing'),
              subtitle: const Text("What's due, what's safe to spend, and your workout"),
              value: prefs.briefing,
              onChanged: (v) => _edit((p) => p.copyWith(briefing: v)),
            ),
            if (prefs.briefing)
              ListTile(
                leading: const Icon(Icons.alarm_rounded),
                title: const Text('Send it at'),
                trailing: Text(
                  _fmt(prefs.briefingMinutes),
                  style: TextStyle(color: c.primary, fontWeight: FontWeight.w700),
                ),
                onTap: () async {
                  final m = await _pickTime(prefs.briefingMinutes);
                  if (m != null) await _edit((p) => p.copyWith(briefingMinutes: m));
                },
              ),
            SwitchListTile(
              secondary: const Icon(Icons.summarize_outlined),
              title: const Text('Monthly report'),
              subtitle: const Text("On the 1st, last month's summary. Your year wrapped on 31 December"),
              value: prefs.monthly,
              onChanged: (v) => _edit((p) => p.copyWith(monthly: v)),
            ),
            const Divider(indent: 16, endIndent: 16),
            ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('Send a test notification'),
              subtitle: Text(
                _allowed != true
                    ? 'Allow notifications to get reminders'
                    : scheduled == null
                    ? 'Planning reminders…'
                    : '$scheduled reminder${scheduled == 1 ? '' : 's'} scheduled',
              ),
              onTap: () async {
                if (_allowed != true) await _allow();
                if (_allowed == true) await NotificationService.instance.showTest();
              },
            ),
          ],
        ),
      ),
    );
  }
}
