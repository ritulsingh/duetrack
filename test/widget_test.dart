import 'package:duetrack/src/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('remaining and status follow payments', () {
    final due = Due(id: 'd1', accountId: 'a1', title: 'EMI 1', dueDate: DateTime(2026, 1, 5), amount: 1000);
    var ledger = Ledger(dues: [due]);
    expect(ledger.remainingFor(due), 1000);
    expect(ledger.statusOf(due, now: DateTime(2026, 1, 10)), DueStatus.overdue);
    ledger = ledger.copyWith(
      payments: [Payment(id: 'p1', dueId: 'd1', accountId: 'a1', amount: 1000, paidOn: DateTime(2026, 1, 4))],
    );
    expect(ledger.isPaid(due), isTrue);
    expect(ledger.statusOf(due, now: DateTime(2026, 1, 10)), DueStatus.paid);
  });

  test('ledger survives a JSON round trip', () {
    final l = Ledger(
      reserve: 500,
      categories: const [Category(id: 'c', name: 'Personal', allowPartial: false)],
    );
    final back = Ledger.fromJson(l.toJson());
    expect(back.reserve, 500);
    expect(back.categories.single.allowPartial, isFalse);
  });
}
