import 'package:duetrack/src/daily/daily.dart';
import 'package:duetrack/src/daily/device_sync.dart';
import 'package:duetrack/src/daily/week_review.dart';
import 'package:duetrack/src/data/models.dart';
import 'package:duetrack/src/sheets/people_money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Tuesday 15 Dec 2026, 10:00.
  final now = DateTime(2026, 12, 15, 10);

  group('subscriptions', () {
    test('next charge rolls to next month, short months clamp', () {
      final netflix = (id: '1', name: 'Netflix', amount: 649.0, day: 10, month: null);
      expect(nextCharge(netflix, now), DateTime(2027, 1, 10));
      final late = (id: '2', name: 'Wi-Fi', amount: 999.0, day: 31, month: null);
      expect(nextCharge(late, DateTime(2027, 2, 2)), DateTime(2027, 2, 28));
      final yearly = (id: '3', name: 'Prime', amount: 1499.0, day: 20, month: 12);
      expect(nextCharge(yearly, now), DateTime(2026, 12, 20));
    });

    test('monthly cost spreads yearly ones', () {
      expect(
        monthlyCost([
          (id: '1', name: 'A', amount: 600.0, day: 1, month: null),
          (id: '2', name: 'B', amount: 1200.0, day: 1, month: 5),
        ]),
        700,
      );
    });

    test('reminder the evening before, then today if that has passed', () {
      final tomorrow = (id: '1', name: 'Netflix', amount: 649.0, day: 16, month: null);
      final r = planSubReminders([tomorrow], 9 * 60, now);
      expect(r.first.at, DateTime(2026, 12, 15, 9).isAfter(now) ? DateTime(2026, 12, 15, 9) : DateTime(2026, 12, 16, 9));
      expect(r.first.title, 'Netflix renews today'); // 9:00 today already passed
      expect(r.every((x) => x.at.isAfter(now)), isTrue);
      expect(r.length, 2); // this month and the next
    });
  });

  test('Sunday review lands on this Sunday evening', () {
    final r = planWeekReview(now)!;
    expect(r.at, DateTime(2026, 12, 20, 19, 30));
    expect(r.payload, '/week');
  });

  test('balances net out per person', () {
    final d = DateTime(2026, 12, 1);
    final b = balances([
      (id: '1', person: 'Rahul', amount: 2000.0, theyOwe: true, date: d, note: ''),
      (id: '2', person: 'Rahul', amount: 500.0, theyOwe: false, date: d, note: ''),
      (id: '3', person: 'Mom', amount: 1000.0, theyOwe: false, date: d, note: ''),
      (id: '4', person: 'Amit', amount: 300.0, theyOwe: true, date: d, note: ''),
      (id: '5', person: 'Amit', amount: 300.0, theyOwe: false, date: d, note: ''),
    ]);
    expect(b, {'Rahul': 1500, 'Mom': -1000});
  });

  test('merchant categories keep the newest pick and skip EMIs', () {
    final m = merchantCategories([
      (desc: 'Swiggy', cat: 'Food'),
      (desc: 'HDFC loan', cat: 'EMI'),
      (desc: 'swiggy ', cat: 'Eating out'),
    ]);
    expect(m, {'swiggy': 'Eating out'});
  });

  test('week review compares with last week and leaves EMIs out', () {
    final e = [
      (date: DateTime(2026, 12, 14), what: 'Lunch', category: 'Food', amount: 300.0),
      (date: DateTime(2026, 12, 15), what: 'Uber', category: 'Travel', amount: 200.0),
      (date: DateTime(2026, 12, 15), what: 'HDFC', category: 'EMI', amount: 9000.0),
      (date: DateTime(2026, 12, 9), what: 'Dinner', category: 'Food', amount: 1000.0),
    ];
    final w = weekReview(const Ledger(), e, now);
    expect(w.start, DateTime(2026, 12, 14));
    expect(w.end, DateTime(2026, 12, 20));
    expect(w.spent, 500);
    expect(w.lastWeek, 1000);
    expect(w.change, -.5);
    expect(w.top.first.key, 'Food');
    expect(w.byDay.take(2), [300, 200]);
  });

  test('widget texts without salary or EMIs', () {
    final t = widgetTexts(flow: null, nextEmi: null, streak: 1, now: now);
    expect(t['safe_value'], 'Add salary');
    expect(t['emi_title'], 'No EMI due');
    expect(t['streak_value'], '1 day');
    final e = widgetTexts(
      flow: null,
      nextEmi: (name: 'SBI', amount: 8000, date: DateTime(2026, 12, 16)),
      streak: 4,
      now: now,
    );
    expect(e['emi_title'], '₹8,000 · tomorrow');
    expect(widgetRoute(Uri.parse('duetrack://quick-add')), '/quick-add');
    expect(widgetRoute(Uri.parse('duetrack://home')), isNull);
  });
}
