import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notifications/notification_service.dart';

/// The monthly spending limit, or null when none is set.
final budgetProvider = NotifierProvider<BudgetPref, double?>(BudgetPref.new);

class BudgetPref extends Notifier<double?> {
  static const _key = 'duetrack.budget';

  @override
  double? build() {
    SharedPreferences.getInstance().then((p) => state = p.getDouble(_key));
    return null;
  }

  Future<void> set(double? v) async {
    state = (v == null || v <= 0) ? null : v;
    final p = await SharedPreferences.getInstance();
    state == null ? await p.remove(_key) : await p.setDouble(_key, state!);
  }
}

/// How spending stands against the limit: 0 = fine, 80 = close, 100 = over.
int budgetLevel(double spent, double budget) => spent >= budget ? 100 : (spent >= budget * .8 ? 80 : 0);

/// Sends one notification per month when spending first passes 80% and
/// again when it goes over the limit.
Future<void> warnIfOverBudget(double spent, double budget, DateTime now) async {
  final level = budgetLevel(spent, budget);
  if (level == 0) return;
  final p = await SharedPreferences.getInstance();
  final month = DateFormat('yyyy-MM').format(now);
  final key = 'duetrack.budgetWarned.$month';
  if ((p.getInt(key) ?? 0) >= level) return;
  await p.setInt(key, level);
  final f = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
  await NotificationService.instance.showNow(
    id: 5,
    title: level == 100 ? 'Over your spending limit' : 'Close to your spending limit',
    body: level == 100
        ? 'You have spent ${f.format(spent)} this month, ${f.format(spent - budget)} over your ${f.format(budget)} limit.'
        : 'You have spent ${f.format(spent)} of your ${f.format(budget)} limit this month.',
    payload: '/spending',
  );
}
