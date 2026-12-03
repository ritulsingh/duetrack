import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../sheets/loan_import.dart';
import 'models.dart';
import 'repository.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

final repositoryProvider = Provider<LedgerRepository>((ref) => LocalLedgerRepository());

final ledgerProvider = AsyncNotifierProvider<LedgerNotifier, Ledger>(LedgerNotifier.new);

/// All changes to the ledger go through here, so there is one place to hook
/// cloud sync or a Sheets export later.
class LedgerNotifier extends AsyncNotifier<Ledger> {
  LedgerRepository get _repo => ref.read(repositoryProvider);

  @override
  Future<Ledger> build() => _repo.load();

  Ledger get _ledger => state.requireValue;

  /// Called after every change made on this phone; cloud sync uploads it.
  static void Function(Ledger ledger, int stamp)? onLocalChange;

  Future<void> _commit(Ledger next) async {
    state = AsyncData(next);
    await _repo.save(next);
    final stamp = await LedgerStamp.set();
    onLocalChange?.call(next, stamp);
  }

  /// Replaces this phone's copy with one from the cloud (no upload back).
  Future<void> replaceFromCloud(Ledger next, int stamp) async {
    state = AsyncData(next);
    await _repo.save(next);
    await LedgerStamp.set(stamp);
  }

  /// The ledger once loaded (waits for the first load if needed).
  Future<Ledger> current() => future;

  // ---------- accounts ----------

  /// Adds an EMI loan and generates its instalment schedule.
  /// Instalments dated before today are recorded as already paid.
  Future<String> addLoan({
    required String name,
    String? categoryId,
    required double principal,
    required double emi,
    required int instalments,
    required DateTime firstEmiDate,
    double? annualRate,
    double? processingFee,
  }) async {
    final account = Account(
      id: newId(),
      type: AccountType.loan,
      name: name,
      categoryId: categoryId,
      createdAt: DateTime.now(),
      principal: principal,
      emi: emi,
      instalments: instalments,
      annualRate: annualRate,
      processingFee: processingFee,
    );
    final today = DateTime.now();
    final dues = <Due>[];
    final payments = <Payment>[];
    for (var i = 0; i < instalments; i++) {
      final date = _addMonths(firstEmiDate, i);
      final due = Due(
        id: newId(),
        accountId: account.id,
        title: 'EMI ${i + 1} of $instalments',
        dueDate: date,
        amount: emi,
        allowPartial: _allowPartial(categoryId),
      );
      dues.add(due);
      if (date.isBefore(DateTime(today.year, today.month, today.day))) {
        payments.add(Payment(id: newId(), dueId: due.id, accountId: account.id, amount: emi, paidOn: date));
      }
    }
    await _commit(
      _ledger.copyWith(
        accounts: [..._ledger.accounts, account],
        dues: [..._ledger.dues, ...dues],
        payments: [..._ledger.payments, ...payments],
      ),
    );
    return account.id;
  }

  /// Adds a loan read from a sheet. Returns false when a loan with the same
  /// name already exists (so importing twice doesn't duplicate).
  ///
  /// With a tenure, EMIs paid and next due date, the schedule starts that
  /// many months before the next due date; EMIs dated before today count as
  /// paid. Without a tenure, the outstanding balance is split into EMIs from
  /// the next due date (moved forward to the future if it has passed), and
  /// "total paid" is kept as one earlier payment.
  /// A loan the sheet says is paid off: added with every EMI already paid, so
  /// it shows under "paid off" and counts in what you've paid over time.
  /// Lenders repeat (several Slice loans), so the start date goes in the name.
  Future<bool> _importPaidOff(ImportedLoan l, DateTime day) async {
    final name = l.start == null ? l.name : '${l.name} · ${DateFormat('d MMM yyyy', 'en_US').format(l.start!)}';
    if (_ledger.accounts.any(
      (a) => a.name.trim().toLowerCase() == name.trim().toLowerCase() && (a.principal ?? 0) == l.principal,
    )) {
      return false;
    }
    final count = (l.paid ?? 0) > 0 ? l.paid! : ((l.tenure ?? 0) > 0 ? l.tenure! : 1);
    final total = (l.totalPaid ?? 0) > 0 ? l.totalPaid! : l.emi * count;
    final each = double.parse((total / count).toStringAsFixed(2));
    var last = l.nextDue ?? l.start ?? day;
    if (last.isAfter(day)) last = day;
    final account = Account(
      id: newId(),
      type: AccountType.loan,
      name: name,
      createdAt: l.start ?? day,
      principal: l.principal,
      emi: l.emi,
      instalments: count,
      annualRate: l.annualRate,
      processingFee: l.fee,
    );
    final dues = <Due>[];
    final payments = <Payment>[];
    for (var n = 0; n < count; n++) {
      final amount = n == count - 1 ? double.parse((total - each * (count - 1)).toStringAsFixed(2)) : each;
      final d = Due(
        id: newId(),
        accountId: account.id,
        title: 'EMI ${n + 1} of $count',
        dueDate: _addMonths(last, n - count + 1),
        amount: amount,
      );
      dues.add(d);
      payments.add(Payment(id: newId(), dueId: d.id, accountId: account.id, amount: amount, paidOn: d.dueDate));
    }
    await _commit(
      _ledger.copyWith(
        accounts: [..._ledger.accounts, account],
        dues: [..._ledger.dues, ...dues],
        payments: [..._ledger.payments, ...payments],
      ),
    );
    return true;
  }

  Future<bool> importLoan(ImportedLoan l, {DateTime? now}) async {
    final today = now ?? DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    if (l.paidOff) return _importPaidOff(l, day);
    if (_ledger.accounts.any((a) => a.name.trim().toLowerCase() == l.name.trim().toLowerCase())) return false;

    if (l.tenure != null && l.tenure! > 0 && l.nextDue != null) {
      final first = _addMonths(l.nextDue!, -(l.paid ?? 0));
      await addLoan(
        name: l.name,
        principal: l.principal,
        emi: l.emi,
        instalments: l.tenure!,
        firstEmiDate: first,
        annualRate: l.annualRate,
        processingFee: l.fee,
      );
      return true;
    }

    final account = Account(
      id: newId(),
      type: AccountType.loan,
      name: l.name,
      createdAt: today,
      principal: l.principal,
      emi: l.emi,
      annualRate: l.annualRate,
      processingFee: l.fee,
    );
    final dues = <Due>[];
    final payments = <Payment>[];
    if ((l.totalPaid ?? 0) > 0) {
      final d = Due(
        id: newId(),
        accountId: account.id,
        title: 'Paid before DueTrack',
        dueDate: l.start ?? day,
        amount: l.totalPaid!,
      );
      dues.add(d);
      payments.add(Payment(id: newId(), dueId: d.id, accountId: account.id, amount: l.totalPaid!, paidOn: d.dueDate));
    }
    var left = l.outstanding ?? 0;
    var date = l.nextDue ?? DateTime(day.year, day.month + 1, 1);
    var i = 0;
    while (date.isBefore(day)) {
      date = _addMonths(l.nextDue!, ++i);
    }
    final count = (left / l.emi).ceil();
    for (var n = 0; n < count; n++) {
      final amt = left < l.emi ? left : l.emi;
      dues.add(
        Due(
          id: newId(),
          accountId: account.id,
          title: 'EMI ${n + 1} of $count',
          dueDate: _addMonths(date, n),
          amount: double.parse(amt.toStringAsFixed(2)),
        ),
      );
      left -= amt;
    }
    await _commit(
      _ledger.copyWith(
        accounts: [..._ledger.accounts, account],
        dues: [..._ledger.dues, ...dues],
        payments: [..._ledger.payments, ...payments],
      ),
    );
    return true;
  }

  Future<String> addCreditCard({required String name, String? categoryId}) async {
    final account = Account(
      id: newId(),
      type: AccountType.creditCard,
      name: name,
      categoryId: categoryId,
      createdAt: DateTime.now(),
    );
    await _commit(_ledger.copyWith(accounts: [..._ledger.accounts, account]));
    return account.id;
  }

  Future<void> addStatement({
    required String accountId,
    required DateTime statementDate,
    required DateTime dueDate,
    required double totalBill,
    double? minimumDue,
  }) async {
    final exists = _ledger
        .duesFor(accountId)
        .any(
          (d) => d.title.startsWith('Statement') && d.dueDate.year == dueDate.year && d.dueDate.month == dueDate.month,
        );
    if (exists) throw StateError('This card already has a statement for that month.');
    final due = Due(
      id: newId(),
      accountId: accountId,
      title: 'Statement ${_monthName(statementDate)}',
      dueDate: dueDate,
      amount: totalBill,
      minimumDue: minimumDue,
      allowPartial: _allowPartial(_ledger.account(accountId)?.categoryId),
    );
    await _commit(_ledger.copyWith(dues: [..._ledger.dues, due]));
  }

  /// A one-time loan that must be repaid in full on one date.
  Future<String> addShortTerm({
    required String name,
    String? categoryId,
    required double repayment,
    required DateTime dueDate,
    double? receivedInBank,
  }) async {
    final account = Account(
      id: newId(),
      type: AccountType.shortTerm,
      name: name,
      categoryId: categoryId,
      createdAt: DateTime.now(),
      principal: repayment,
      receivedInBank: receivedInBank,
    );
    final due = Due(
      id: newId(),
      accountId: account.id,
      title: 'Repayment',
      dueDate: dueDate,
      amount: repayment,
      allowPartial: false,
    );
    await _commit(_ledger.copyWith(accounts: [..._ledger.accounts, account], dues: [..._ledger.dues, due]));
    return account.id;
  }

  Future<void> deleteAccount(String id) => _commit(
    _ledger.copyWith(
      accounts: _ledger.accounts.where((a) => a.id != id).toList(),
      dues: _ledger.dues.where((d) => d.accountId != id).toList(),
      payments: _ledger.payments.where((p) => p.accountId != id).toList(),
    ),
  );

  // ---------- payments ----------

  Future<void> recordPayment({required String dueId, required double amount, DateTime? paidOn}) async {
    final due = _ledger.due(dueId);
    if (due == null) throw StateError('Due not found.');
    final remaining = _ledger.remainingFor(due);
    if (!due.allowPartial && (amount - remaining).abs() > 0.005) {
      throw StateError('This is a one-time payment. Pay the full amount.');
    }
    final p = Payment(
      id: newId(),
      dueId: dueId,
      accountId: due.accountId,
      amount: amount,
      paidOn: paidOn ?? DateTime.now(),
    );
    await _commit(_ledger.copyWith(payments: [..._ledger.payments, p]));
  }

  Future<void> markPaid(String dueId) async {
    final due = _ledger.due(dueId);
    if (due == null) return;
    final remaining = _ledger.remainingFor(due);
    if (remaining <= 0) return;
    await recordPayment(dueId: dueId, amount: remaining);
  }

  /// Fixes a payment entered wrongly: a different amount or day.
  Future<void> updatePayment(String id, {required double amount, required DateTime paidOn}) {
    if (amount <= 0) throw StateError('Enter an amount above zero.');
    return _commit(
      _ledger.copyWith(
        payments: [
          for (final p in _ledger.payments)
            p.id == id
                ? Payment(
                    id: p.id,
                    dueId: p.dueId,
                    accountId: p.accountId,
                    amount: amount,
                    paidOn: paidOn,
                    note: p.note,
                  )
                : p,
        ],
      ),
    );
  }

  // ---------- savings goals ----------

  Future<void> saveGoal(Goal g) => _commit(
    _ledger.copyWith(
      goals: [
        for (final x in _ledger.goals)
          if (x.id != g.id) x,
        g,
      ]..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
    ),
  );

  Future<void> deleteGoal(String id) =>
      _commit(_ledger.copyWith(goals: _ledger.goals.where((g) => g.id != id).toList()));

  /// Puts money in (or takes it out, with a negative amount).
  Future<Goal?> addToGoal(String id, double amount) async {
    final g = _ledger.goals.where((x) => x.id == id).firstOrNull;
    if (g == null) return null;
    final next = g.copyWith(saved: (g.saved + amount).clamp(0, double.infinity).toDouble());
    await saveGoal(next);
    return next;
  }

  Future<void> deletePayment(String id) =>
      _commit(_ledger.copyWith(payments: _ledger.payments.where((p) => p.id != id).toList()));

  // ---------- categories & reserve ----------

  Future<void> upsertCategory(Category c) {
    final exists = _ledger.categories.any((x) => x.id == c.id);
    final dupName = _ledger.categories.any((x) => x.id != c.id && x.name.toLowerCase() == c.name.toLowerCase());
    if (dupName) throw StateError('This category name is already in use.');
    return _commit(
      _ledger.copyWith(
        categories: exists ? _ledger.categories.map((x) => x.id == c.id ? c : x).toList() : [..._ledger.categories, c],
      ),
    );
  }

  Future<void> deleteCategory(String id) =>
      _commit(_ledger.copyWith(categories: _ledger.categories.where((c) => c.id != id).toList()));

  Future<void> setReserve(double amount) => _commit(_ledger.copyWith(reserve: amount));

  // ---------- helpers ----------

  bool _allowPartial(String? categoryId) => _ledger.category(categoryId)?.allowPartial ?? true;

  static DateTime _addMonths(DateTime d, int months) {
    final base = DateTime(d.year, d.month + months, 1); // handles going back across years
    final lastDay = DateTime(base.year, base.month + 1, 0).day;
    return DateTime(base.year, base.month, d.day > lastDay ? lastDay : d.day);
  }

  static String _monthName(DateTime d) {
    const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${names[d.month - 1]} ${d.year}';
  }
}
