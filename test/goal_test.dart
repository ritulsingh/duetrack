import 'package:duetrack/src/cloud/ledger_merge.dart';
import 'package:duetrack/src/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 2);
  final laptop = Goal(
    id: 'g1',
    name: 'Laptop',
    target: 60000,
    saved: 12000,
    deadline: DateTime(2027, 6, 30),
    createdAt: now,
  );

  test('monthly plan to reach a goal in time', () {
    expect(laptop.left, 48000);
    expect(laptop.monthsLeft(now), 6);
    expect(laptop.perMonth(now), 8000);
    expect(laptop.progress, closeTo(.2, .001));
    expect(laptop.copyWith(saved: 60000).reached, isTrue);
    expect(laptop.copyWith(saved: 60000).perMonth(now), isNull);
  });

  test('goals survive a save and a cloud merge', () {
    final l = Ledger(goals: [laptop]);
    final back = Ledger.fromJson(l.toJson());
    expect(back.goals.single.name, 'Laptop');
    expect(back.goals.single.deadline, DateTime(2027, 6, 30));
    final trip = Goal(id: 'g2', name: 'Goa', target: 20000, createdAt: now);
    final merged = mergeLedgers(Ledger(goals: [laptop]), Ledger(goals: [trip]));
    expect(merged.goals.map((g) => g.id), ['g1', 'g2']);
    expect(hasUserData(Ledger(goals: [trip])), isTrue);
  });
}
