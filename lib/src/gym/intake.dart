import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Today's water (glasses) and protein (grams), with your daily targets.
typedef Intake = ({String day, int water, int protein, int waterGoal, int proteinGoal});

String _key(DateTime d) => '${d.year}-${d.month}-${d.day}';

final intakeProvider = NotifierProvider<IntakeLog, Intake>(IntakeLog.new);

class IntakeLog extends Notifier<Intake> {
  static const _today = 'duetrack.intake', _goals = 'duetrack.intake.goals';

  @override
  Intake build() {
    SharedPreferences.getInstance().then((p) {
      final g = jsonDecode(p.getString(_goals) ?? '{}') as Map;
      final t = jsonDecode(p.getString(_today) ?? '{}') as Map;
      final today = _key(DateTime.now());
      final same = t['day'] == today;
      state = (
        day: today,
        water: same ? (t['water'] as num? ?? 0).toInt() : 0,
        protein: same ? (t['protein'] as num? ?? 0).toInt() : 0,
        waterGoal: (g['water'] as num? ?? 8).toInt(),
        proteinGoal: (g['protein'] as num? ?? 120).toInt(),
      );
    });
    return (day: _key(DateTime.now()), water: 0, protein: 0, waterGoal: 8, proteinGoal: 120);
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_today, jsonEncode({'day': state.day, 'water': state.water, 'protein': state.protein}));
    await p.setString(_goals, jsonEncode({'water': state.waterGoal, 'protein': state.proteinGoal}));
  }

  /// Adds (or with a negative value, takes back) glasses and grams. A new
  /// day starts from zero.
  Future<void> add({int water = 0, int protein = 0}) {
    final today = _key(DateTime.now());
    final same = state.day == today;
    state = (
      day: today,
      water: ((same ? state.water : 0) + water).clamp(0, 99),
      protein: ((same ? state.protein : 0) + protein).clamp(0, 999),
      waterGoal: state.waterGoal,
      proteinGoal: state.proteinGoal,
    );
    return _save();
  }

  Future<void> setGoals({required int water, required int protein}) {
    state = (
      day: state.day,
      water: state.water,
      protein: state.protein,
      waterGoal: water.clamp(1, 30),
      proteinGoal: protein.clamp(10, 400),
    );
    return _save();
  }
}
