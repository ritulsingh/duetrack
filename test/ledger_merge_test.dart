import 'package:duetrack/src/cloud/ledger_merge.dart';
import 'package:duetrack/src/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t = DateTime(2026, 12, 1);
  Account acc(String id, String name) => Account(id: id, type: AccountType.loan, name: name, createdAt: t);

  test('first link keeps loans from both the phone and the cloud', () {
    final cloud = Ledger(accounts: [acc('a', 'SBI Edu Loan')], reserve: 5000);
    final phone = Ledger(accounts: [acc('b', 'HDFC Personal Loan')]);
    final m = mergeLedgers(cloud, phone);
    expect(m.accounts.map((a) => a.name), ['SBI Edu Loan', 'HDFC Personal Loan']);
    expect(m.reserve, 5000);
  });

  test('same item on both sides is kept once, preferred side wins', () {
    final cloud = Ledger(accounts: [acc('a', 'Navi Loan (cloud)')]);
    final phone = Ledger(accounts: [acc('a', 'Navi Loan (phone)')]);
    expect(mergeLedgers(cloud, phone).accounts.single.name, 'Navi Loan (cloud)');
  });

  test('empty starter ledger has no user data', () {
    expect(
      hasUserData(
        const Ledger(
          categories: [Category(id: 'c', name: 'Personal')],
        ),
      ),
      isFalse,
    );
    expect(hasUserData(Ledger(accounts: [acc('a', 'x')])), isTrue);
  });

  test('ledger JSON keeps only Firestore-safe types', () {
    final l = Ledger(
      accounts: [acc('a', 'x')],
      dues: [Due(id: 'd', accountId: 'a', title: 'EMI 1', dueDate: t, amount: 100)],
    );
    void check(Object? v) {
      if (v is Map) return v.values.forEach(check);
      if (v is List) return v.forEach(check);
      expect(v == null || v is String || v is num || v is bool, isTrue, reason: '$v');
    }

    check(l.toJson());
    expect(Ledger.fromJson(l.toJson()).dues.single.amount, 100);
  });
}
