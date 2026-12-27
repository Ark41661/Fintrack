import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';

class FinancialSummary {
  const FinancialSummary({
    required this.totalBalance,
    required this.allocatedFunds,
    required this.freeCash,
    required this.upcomingBillsAmount,
    required this.trueFreeCash,
    required this.monthlyIncome,
    required this.monthlyExpense,
    required this.monthlyNet,
    required this.savingsRate,
  });

  final double totalBalance;
  final double allocatedFunds;
  final double freeCash;
  final double upcomingBillsAmount;
  final double trueFreeCash;
  final double monthlyIncome;
  final double monthlyExpense;
  final double monthlyNet;
  final double savingsRate;
}

class NetWorthPoint {
  const NetWorthPoint({
    required this.label,
    required this.month,
    required this.netWorth,
  });

  final String label;
  final DateTime month;
  final double netWorth;
}

class SpendingPace {
  const SpendingPace({
    required this.totalBudget,
    required this.totalSpent,
    required this.expectedByToday,
    required this.deltaAmount,
    required this.daysElapsed,
    required this.daysInMonth,
  });

  final double totalBudget;
  final double totalSpent;
  final double expectedByToday;
  final double deltaAmount; // positif = lebih hemat dari jadwal, negatif = lebih cepat boros
  final int daysElapsed;
  final int daysInMonth;

  double get elapsedRatio => daysInMonth > 0 ? (daysElapsed / daysInMonth).clamp(0.0, 1.0) : 0;
  double get spentRatio => totalBudget > 0 ? (totalSpent / totalBudget) : 0;
  bool get hasBudget => totalBudget > 0;
}

class BalanceCalculator {
  BalanceCalculator(this._db);

  final AppDatabase _db;

  static const _shortMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  static bool isPlanStatusAllocated(String status) =>
      status == PlanStatus.active ||
      status == PlanStatus.funded ||
      status == PlanStatus.overdue;

  Future<double> calculateAccountBalance(String accountId) async {
    final account = await _db.getAccountById(accountId);
    if (account == null) return 0;

    final txs = await _db.getTransactionsForAccount(accountId);
    double balance = account.initialBalance;

    for (final tx in txs) {
      if (tx.accountId == accountId) {
        switch (tx.type) {
          case TransactionTypes.income:
            balance += tx.amount;
          case TransactionTypes.expense:
            balance -= tx.amount;
          case TransactionTypes.transfer:
            balance -= tx.amount + tx.feeAmount;
          case TransactionTypes.adjustment:
            balance += tx.amount;
        }
      }
      if (tx.toAccountId == accountId && tx.type == TransactionTypes.transfer) {
        balance += tx.amount;
      }
    }
    return balance;
  }

  /// Menghitung saldo seluruh rekening dalam 2 query (menghindari N+1).
  Future<Map<String, double>> calculateAllAccountBalances({bool activeOnly = false}) async {
    final accounts = activeOnly
        ? await _db.getActiveAccounts()
        : await _db.getAllAccounts();
    final txs = await _db.getAllTransactions();

    final balances = <String, double>{
      for (final a in accounts) a.id: a.initialBalance,
    };

    for (final tx in txs) {
      if (balances.containsKey(tx.accountId)) {
        switch (tx.type) {
          case TransactionTypes.income:
            balances[tx.accountId] = balances[tx.accountId]! + tx.amount;
          case TransactionTypes.expense:
            balances[tx.accountId] = balances[tx.accountId]! - tx.amount;
          case TransactionTypes.transfer:
            balances[tx.accountId] =
                balances[tx.accountId]! - (tx.amount + tx.feeAmount);
          case TransactionTypes.adjustment:
            balances[tx.accountId] = balances[tx.accountId]! + tx.amount;
        }
      }
      if (tx.toAccountId != null &&
          tx.type == TransactionTypes.transfer &&
          balances.containsKey(tx.toAccountId)) {
        balances[tx.toAccountId!] = balances[tx.toAccountId!]! + tx.amount;
      }
    }

    return balances;
  }

  /// Menghitung dana yang terkunci di rencana AKTIF (active/funded/overdue) per rekening.
  Future<Map<String, double>> calculateAllAccountLockedAmounts() async {
    final activePlans = await _db.getActivePlans();
    final activePlanIds = {for (final p in activePlans) p.id};
    if (activePlanIds.isEmpty) return {};

    final sources = await _db.getAllPlanSources();
    final locked = <String, double>{};
    for (final s in sources) {
      if (activePlanIds.contains(s.planId)) {
        locked[s.accountId] = (locked[s.accountId] ?? 0) + s.amount;
      }
    }
    return locked;
  }

  Future<double> calculateAccountLockedAmount(String accountId) async {
    final lockedMap = await calculateAllAccountLockedAmounts();
    return lockedMap[accountId] ?? 0;
  }

  Future<double> calculateAccountFreeCash(String accountId) async {
    final balance = await calculateAccountBalance(accountId);
    final locked = await calculateAccountLockedAmount(accountId);
    return balance - locked;
  }

  Future<double> calculateTotalBalance() async {
    final balances = await calculateAllAccountBalances(activeOnly: true);
    return balances.values.fold<double>(0, (sum, v) => sum + v);
  }

  Future<double> calculateAllocatedFunds() async {
    final plans = await _db.getActivePlans();
    return plans.fold<double>(0, (sum, p) => sum + p.currentAmount);
  }

  Future<double> calculateFreeCash() async {
    final total = await calculateTotalBalance();
    final allocated = await calculateAllocatedFunds();
    return total - allocated;
  }

  /// Total tagihan pengeluaran rutin aktif bulan ini yang BELUM lunas (untuk True Safe-to-Spend).
  Future<double> calculateUnpaidRecurringBills({DateTime? forMonth}) async {
    final now = forMonth ?? DateTime.now();
    final start = DateTime(now.year, now.month);
    final end = DateTime(now.year, now.month + 1);
    final txs = await _db.getTransactionsInRange(start, end);
    final recurring = await _db.getActiveRecurring();

    double unpaid = 0;
    for (final r in recurring) {
      if (r.type != TransactionTypes.expense) continue;
      final paid = txs.any((t) =>
          t.note.contains(r.name) && (t.amount - r.amount).abs() < 0.01);
      if (!paid) {
        unpaid += r.amount;
      }
    }
    return unpaid;
  }

  Future<FinancialSummary> getFinancialSummary({DateTime? forMonth}) async {
    final now = forMonth ?? DateTime.now();
    final start = DateTime(now.year, now.month);
    final end = DateTime(now.year, now.month + 1);

    final txs = await _db.getTransactionsInRange(start, end);
    double income = 0;
    double expense = 0;

    for (final tx in txs) {
      switch (tx.type) {
        case TransactionTypes.income:
          income += tx.amount;
        case TransactionTypes.expense:
          expense += tx.amount;
        case TransactionTypes.transfer:
          expense += tx.feeAmount;
        case TransactionTypes.adjustment:
          if (tx.amount < 0) {
            expense += tx.amount.abs();
          } else {
            income += tx.amount;
          }
      }
    }

    final total = await calculateTotalBalance();
    final allocated = await calculateAllocatedFunds();
    final upcomingBills = await calculateUnpaidRecurringBills(forMonth: now);
    final free = total - allocated;
    final trueFree = free - upcomingBills;
    final net = income - expense;
    final savingsRate = income > 0 ? (net / income * 100) : 0.0;

    return FinancialSummary(
      totalBalance: total,
      allocatedFunds: allocated,
      freeCash: free,
      upcomingBillsAmount: upcomingBills,
      trueFreeCash: trueFree,
      monthlyIncome: income,
      monthlyExpense: expense,
      monthlyNet: net,
      savingsRate: savingsRate,
    );
  }

  /// Rekonstruksi tren Kekayaan Bersih (Net Worth) N bulan terakhir dari saldo saat ini & riwayat transaksi.
  Future<List<NetWorthPoint>> getNetWorthHistory({int months = 6}) async {
    final now = DateTime.now();
    final activeAccounts = await _db.getActiveAccounts();
    final activeIds = {for (final a in activeAccounts) a.id};
    final allTxs = await _db.getAllTransactions();
    final currentTotal = await calculateTotalBalance();

    // Hitung net delta per bulan (tahun-bulan) untuk rekening aktif.
    final monthlyDelta = <String, double>{};
    for (final tx in allTxs) {
      final key = '${tx.date.year}-${tx.date.month}';
      double delta = 0;
      final fromActive = activeIds.contains(tx.accountId);
      final toActive = tx.toAccountId != null && activeIds.contains(tx.toAccountId);

      switch (tx.type) {
        case TransactionTypes.income:
          if (fromActive) delta += tx.amount;
        case TransactionTypes.expense:
          if (fromActive) delta -= tx.amount;
        case TransactionTypes.transfer:
          if (fromActive) delta -= (tx.amount + tx.feeAmount);
          if (toActive) delta += tx.amount;
        case TransactionTypes.adjustment:
          if (fromActive) delta += tx.amount;
      }
      monthlyDelta[key] = (monthlyDelta[key] ?? 0) + delta;
    }

    // Jalan mundur dari bulan sekarang ke (months - 1) bulan sebelumnya.
    final points = <NetWorthPoint>[];
    var running = currentTotal;
    for (var i = 0; i < months; i++) {
      final m = DateTime(now.year, now.month - i, 1);
      points.add(NetWorthPoint(
        label: _shortMonths[m.month - 1],
        month: m,
        netWorth: running,
      ));
      final key = '${m.year}-${m.month}';
      running -= (monthlyDelta[key] ?? 0);
    }

    return points.reversed.toList();
  }

  /// Menghitung laju belanja (Spending Pace) vs tanggal berjalan ala Copilot Money.
  Future<SpendingPace> getSpendingPace({DateTime? forMonth}) async {
    final now = forMonth ?? DateTime.now();
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(now.year, now.month + 1, 1);
    final daysInMonth = end.difference(start).inDays;
    final daysElapsed = now.day.clamp(1, daysInMonth);

    final budgets = await _db.getBudgetsForMonth(now.month, now.year);
    if (budgets.isEmpty) {
      return SpendingPace(
        totalBudget: 0,
        totalSpent: 0,
        expectedByToday: 0,
        deltaAmount: 0,
        daysElapsed: daysElapsed,
        daysInMonth: daysInMonth,
      );
    }

    final txs = await _db.getTransactionsInRange(start, end);
    final budgetedCatIds = {for (final b in budgets) b.categoryId};
    final totalBudget = budgets.fold<double>(0, (s, b) => s + b.amount);
    final totalSpent = txs
        .where((t) =>
            t.type == TransactionTypes.expense &&
            t.categoryId != null &&
            budgetedCatIds.contains(t.categoryId))
        .fold<double>(0, (s, t) => s + t.amount);

    final expected = totalBudget * (daysElapsed / daysInMonth);
    return SpendingPace(
      totalBudget: totalBudget,
      totalSpent: totalSpent,
      expectedByToday: expected,
      deltaAmount: expected - totalSpent,
      daysElapsed: daysElapsed,
      daysInMonth: daysInMonth,
    );
  }

  Future<double> getCategorySpending(String categoryId, int month, int year) async {
    final start = DateTime(year, month);
    final end = DateTime(year, month + 1);
    final txs = await _db.getTransactionsInRange(start, end);
    return txs
        .where((t) =>
            t.type == TransactionTypes.expense && t.categoryId == categoryId)
        .fold<double>(0, (sum, t) => sum + t.amount);
  }

  static Map<String, dynamic> calculateFinancialSummaryPure(
    List<Account> accounts,
    List<PlanAllocation> plans, {
    Map<String, double>? accountBalances,
  }) {
    final total = accounts.where((a) => a.isActive).fold<double>(
          0,
          (s, a) => s + (accountBalances?[a.id] ?? a.initialBalance),
        );
    final allocated = plans
        .where((p) => isPlanStatusAllocated(p.status))
        .fold<double>(0, (s, p) => s + p.currentAmount);
    final safe = (total - allocated).clamp(0, double.infinity).toDouble();
    final pct = total > 0 ? (allocated / total * 100) : 0;
    return {
      'totalBalance': total,
      'totalAllocatedInPlans': allocated,
      'safeToSpend': safe,
      'allocatedPercentage': pct.round().clamp(0, 100),
    };
  }

  static double getAccountAllocatedAmountPure(
    String accountId,
    List<PlanAllocation> plans,
    List<PlanAllocationSource> sources,
  ) {
    final activeIds = {
      for (final p in plans)
        if (isPlanStatusAllocated(p.status)) p.id,
    };
    return sources
        .where((s) => s.accountId == accountId && activeIds.contains(s.planId))
        .fold<double>(0, (a, s) => a + s.amount);
  }
}
