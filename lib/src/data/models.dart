// Core data model. Every record is plain JSON so it can be stored locally
// today and pushed to Firestore / Google Sheets later without changes.

enum AccountType { loan, creditCard, shortTerm }

extension AccountTypeX on AccountType {
  String get label => switch (this) {
        AccountType.loan => 'EMI loan',
        AccountType.creditCard => 'Credit card',
        AccountType.shortTerm => 'Short-term loan',
      };
}

class Category {
  final String id;
  final String name;
  final bool allowPartial;

  const Category({required this.id, required this.name, this.allowPartial = true});

  Category copyWith({String? name, bool? allowPartial}) => Category(
        id: id,
        name: name ?? this.name,
        allowPartial: allowPartial ?? this.allowPartial,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'allowPartial': allowPartial};

  factory Category.fromJson(Map<String, dynamic> j) => Category(
        id: j['id'] as String,
        name: j['name'] as String,
        allowPartial: j['allowPartial'] as bool? ?? true,
      );
}

/// A lender, card or short-term loan the user owes money to.
class Account {
  final String id;
  final AccountType type;
  final String name;
  final String? categoryId;
  final DateTime createdAt;

  // Loan fields
  final double? principal;
  final double? emi;
  final int? instalments;
  final double? annualRate;
  final double? processingFee;

  // Short-term loan fields
  final double? receivedInBank;

  final String? note;

  const Account({
    required this.id,
    required this.type,
    required this.name,
    required this.createdAt,
    this.categoryId,
    this.principal,
    this.emi,
    this.instalments,
    this.annualRate,
    this.processingFee,
    this.receivedInBank,
    this.note,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'name': name,
        'categoryId': categoryId,
        'createdAt': createdAt.toIso8601String(),
        'principal': principal,
        'emi': emi,
        'instalments': instalments,
        'annualRate': annualRate,
        'processingFee': processingFee,
        'receivedInBank': receivedInBank,
        'note': note,
      };

  factory Account.fromJson(Map<String, dynamic> j) => Account(
        id: j['id'] as String,
        type: AccountType.values.byName(j['type'] as String),
        name: j['name'] as String,
        categoryId: j['categoryId'] as String?,
        createdAt: DateTime.parse(j['createdAt'] as String),
        principal: (j['principal'] as num?)?.toDouble(),
        emi: (j['emi'] as num?)?.toDouble(),
        instalments: j['instalments'] as int?,
        annualRate: (j['annualRate'] as num?)?.toDouble(),
        processingFee: (j['processingFee'] as num?)?.toDouble(),
        receivedInBank: (j['receivedInBank'] as num?)?.toDouble(),
        note: j['note'] as String?,
      );
}

/// One amount that must be paid by a date: an EMI, a card statement,
/// or a short-term loan repayment.
class Due {
  final String id;
  final String accountId;
  final String title;
  final DateTime dueDate;
  final double amount;
  final double? minimumDue;
  final bool allowPartial;

  const Due({
    required this.id,
    required this.accountId,
    required this.title,
    required this.dueDate,
    required this.amount,
    this.minimumDue,
    this.allowPartial = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'accountId': accountId,
        'title': title,
        'dueDate': dueDate.toIso8601String(),
        'amount': amount,
        'minimumDue': minimumDue,
        'allowPartial': allowPartial,
      };

  factory Due.fromJson(Map<String, dynamic> j) => Due(
        id: j['id'] as String,
        accountId: j['accountId'] as String,
        title: j['title'] as String,
        dueDate: DateTime.parse(j['dueDate'] as String),
        amount: (j['amount'] as num).toDouble(),
        minimumDue: (j['minimumDue'] as num?)?.toDouble(),
        allowPartial: j['allowPartial'] as bool? ?? true,
      );
}

class Payment {
  final String id;
  final String dueId;
  final String accountId;
  final double amount;
  final DateTime paidOn;
  final String? note;

  const Payment({
    required this.id,
    required this.dueId,
    required this.accountId,
    required this.amount,
    required this.paidOn,
    this.note,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'dueId': dueId,
        'accountId': accountId,
        'amount': amount,
        'paidOn': paidOn.toIso8601String(),
        'note': note,
      };

  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
        id: j['id'] as String,
        dueId: j['dueId'] as String,
        accountId: j['accountId'] as String,
        amount: (j['amount'] as num).toDouble(),
        paidOn: DateTime.parse(j['paidOn'] as String),
        note: j['note'] as String?,
      );
}

enum DueStatus { paid, partPaid, overdue, dueToday, dueSoon, upcoming }

/// Something you're saving for: "Laptop, ₹60,000 by June".
class Goal {
  final String id;
  final String name;
  final double target;
  final double saved;
  final DateTime? deadline;
  final DateTime createdAt;

  const Goal({
    required this.id,
    required this.name,
    required this.target,
    required this.createdAt,
    this.saved = 0,
    this.deadline,
  });

  double get left => (target - saved).clamp(0, double.infinity).toDouble();
  double get progress => target <= 0 ? 0 : (saved / target).clamp(0.0, 1.0);
  bool get reached => saved >= target - 0.005;

  /// Whole months from [now] to the deadline (at least 1), or null.
  int? monthsLeft(DateTime now) {
    final d = deadline;
    if (d == null) return null;
    final m = (d.year - now.year) * 12 + d.month - now.month + (d.day >= now.day ? 0 : -1);
    return m < 1 ? 1 : m;
  }

  /// What to put aside each month to make it in time.
  double? perMonth(DateTime now) {
    final m = monthsLeft(now);
    return m == null || reached ? null : left / m;
  }

  Goal copyWith({String? name, double? target, double? saved, DateTime? deadline, bool clearDeadline = false}) => Goal(
        id: id,
        name: name ?? this.name,
        target: target ?? this.target,
        saved: saved ?? this.saved,
        deadline: clearDeadline ? null : (deadline ?? this.deadline),
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'target': target,
        'saved': saved,
        'deadline': deadline?.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory Goal.fromJson(Map<String, dynamic> j) => Goal(
        id: j['id'] as String,
        name: j['name'] as String,
        target: (j['target'] as num).toDouble(),
        saved: (j['saved'] as num?)?.toDouble() ?? 0,
        deadline: j['deadline'] == null ? null : DateTime.parse(j['deadline'] as String),
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

/// Everything the app stores, as one immutable snapshot.
class Ledger {
  final List<Category> categories;
  final List<Account> accounts;
  final List<Due> dues;
  final List<Payment> payments;
  final double reserve;
  final List<Goal> goals;

  const Ledger({
    this.categories = const [],
    this.accounts = const [],
    this.dues = const [],
    this.payments = const [],
    this.reserve = 0,
    this.goals = const [],
  });

  Ledger copyWith({
    List<Category>? categories,
    List<Account>? accounts,
    List<Due>? dues,
    List<Payment>? payments,
    double? reserve,
    List<Goal>? goals,
  }) =>
      Ledger(
        categories: categories ?? this.categories,
        accounts: accounts ?? this.accounts,
        dues: dues ?? this.dues,
        payments: payments ?? this.payments,
        reserve: reserve ?? this.reserve,
        goals: goals ?? this.goals,
      );

  Map<String, dynamic> toJson() => {
        'version': 1,
        'categories': categories.map((e) => e.toJson()).toList(),
        'accounts': accounts.map((e) => e.toJson()).toList(),
        'dues': dues.map((e) => e.toJson()).toList(),
        'payments': payments.map((e) => e.toJson()).toList(),
        'reserve': reserve,
        'goals': goals.map((e) => e.toJson()).toList(),
      };

  factory Ledger.fromJson(Map<String, dynamic> j) {
    List<T> list<T>(String k, T Function(Map<String, dynamic>) f) =>
        ((j[k] as List?) ?? const []).map((e) => f(Map<String, dynamic>.from(e as Map))).toList();
    return Ledger(
      categories: list('categories', Category.fromJson),
      accounts: list('accounts', Account.fromJson),
      dues: list('dues', Due.fromJson),
      payments: list('payments', Payment.fromJson),
      reserve: (j['reserve'] as num?)?.toDouble() ?? 0,
      goals: list('goals', Goal.fromJson),
    );
  }

  // ---------- queries ----------

  Account? account(String id) => accounts.where((a) => a.id == id).firstOrNull;
  Due? due(String id) => dues.where((d) => d.id == id).firstOrNull;
  Category? category(String? id) => id == null ? null : categories.where((c) => c.id == id).firstOrNull;

  double paidFor(String dueId) =>
      payments.where((p) => p.dueId == dueId).fold(0.0, (s, p) => s + p.amount);

  double remainingFor(Due d) => (d.amount - paidFor(d.id)).clamp(0, double.infinity).toDouble();

  bool isPaid(Due d) => remainingFor(d) < 0.005;

  DueStatus statusOf(Due d, {DateTime? now}) {
    final today = _day(now ?? DateTime.now());
    if (isPaid(d)) return DueStatus.paid;
    final day = _day(d.dueDate);
    if (day.isBefore(today)) return DueStatus.overdue;
    if (day == today) return DueStatus.dueToday;
    if (paidFor(d.id) > 0) return DueStatus.partPaid;
    if (day.difference(today).inDays <= 7) return DueStatus.dueSoon;
    return DueStatus.upcoming;
  }

  List<Due> duesFor(String accountId) =>
      dues.where((d) => d.accountId == accountId).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));

  List<Payment> paymentsFor(String accountId) =>
      payments.where((p) => p.accountId == accountId).toList()..sort((a, b) => b.paidOn.compareTo(a.paidOn));

  List<Due> get openDues =>
      dues.where((d) => !isPaid(d)).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));

  double outstandingFor(String accountId) =>
      duesFor(accountId).fold(0.0, (s, d) => s + remainingFor(d));

  double get totalOutstanding => openDues.fold(0.0, (s, d) => s + remainingFor(d));

  double leftThisMonth({DateTime? now}) {
    final n = now ?? DateTime.now();
    final end = DateTime(n.year, n.month + 1, 1);
    return openDues.where((d) => d.dueDate.isBefore(end)).fold(0.0, (s, d) => s + remainingFor(d));
  }

  List<Due> duesOn(DateTime day) => dues.where((d) => _day(d.dueDate) == _day(day)).toList();

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
}
