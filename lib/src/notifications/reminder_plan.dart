import 'package:intl/intl.dart';

import '../data/models.dart';
import 'reminder_prefs.dart';

/// One notification to schedule, in local time.
class PlannedReminder {
  final DateTime at;
  final String title;
  final String body;

  /// App route to open when tapped, e.g. /due/abc.
  final String payload;

  const PlannedReminder({required this.at, required this.title, required this.body, required this.payload});

  @override
  String toString() => '$at  $title — $body';
}

/// iOS keeps at most 64 pending notifications; stay well under it.
const maxScheduled = 48;

final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
String _money(double v) => _inr.format(v.roundToDouble());

DateTime _at(DateTime day, int minutes) => DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);

/// Works out which due reminders to send over the next [horizonDays] days.
/// Pure function, so it can be tested without a device.
List<PlannedReminder> planDueReminders(Ledger ledger, ReminderPrefs prefs, DateTime now, {int horizonDays = 60}) {
  if (!prefs.dues) return const [];
  final out = <PlannedReminder>[];
  final today = DateTime(now.year, now.month, now.day);
  final horizon = today.add(Duration(days: horizonDays));
  final dayFmt = DateFormat('EEE, d MMM');

  for (final due in ledger.openDues) {
    final day = DateTime(due.dueDate.year, due.dueDate.month, due.dueDate.day);
    if (day.isAfter(horizon)) continue;
    final account = ledger.account(due.accountId);
    final name = account?.name ?? 'Payment';
    final left = ledger.remainingFor(due);
    final minNote = due.minimumDue != null && due.minimumDue! < left ? ' (minimum ${_money(due.minimumDue!)})' : '';
    final payload = '/due/${due.id}';

    if (prefs.daysBefore > 0) {
      final early = _at(day.subtract(Duration(days: prefs.daysBefore)), prefs.dueMinutes);
      if (early.isAfter(now)) {
        final when = prefs.daysBefore == 1 ? 'tomorrow' : 'in ${prefs.daysBefore} days';
        out.add(
          PlannedReminder(
            at: early,
            title: '${_money(left)} due $when',
            body: '$name · ${due.title} · ${dayFmt.format(day)}$minNote',
            payload: payload,
          ),
        );
      }
    }
    final onDay = _at(day, prefs.dueMinutes);
    if (onDay.isAfter(now)) {
      out.add(
        PlannedReminder(
          at: onDay,
          title: '${_money(left)} due today',
          body: '$name · ${due.title}$minNote. Tap to mark it paid.',
          payload: payload,
        ),
      );
    }
  }

  // One gentle nudge for anything already overdue, at the next reminder time.
  final overdue = ledger.openDues
      .where((d) => DateTime(d.dueDate.year, d.dueDate.month, d.dueDate.day).isBefore(today))
      .toList();
  if (overdue.isNotEmpty) {
    var at = _at(today, prefs.dueMinutes);
    if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
    final total = overdue.fold(0.0, (s, d) => s + ledger.remainingFor(d));
    out.add(
      PlannedReminder(
        at: at,
        title: overdue.length == 1 ? '1 payment is overdue' : '${overdue.length} payments are overdue',
        body: '${_money(total)} still to pay. Tap to review.',
        payload: overdue.length == 1 ? '/due/${overdue.first.id}' : '/',
      ),
    );
  }

  out.sort((a, b) => a.at.compareTo(b.at));
  return out.take(maxScheduled).toList();
}
