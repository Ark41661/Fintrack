import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';

class FinancialSummary {
  const FinancialSummary({
    required this.totalBalance,
    required this.allocatedFunds,
    required this.freeCash,
    required this.monthlyIncome,
    required this.monthlyExpense,
    required this.monthlyNet,
  });

  final double totalBalance;
  final double allocatedFunds;
  final double freeCash;
  final double monthlyIncome;
  final double monthlyExpense;
  final double monthlyNet;
}

class BalanceCalculator {
  BalanceCalculator(this._db);

  final AppDatabase _db;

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

  Future<double> calculateTotalBalance() async {
    final accounts = await _db.getActiveAccounts();
    double total = 0;
    for (final account in accounts) {
      total += await calculateAccountBalance(account.id);
    }
    return total;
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

    return FinancialSummary(
      totalBalance: total,
      allocatedFunds: allocated,
      freeCash: total - allocated,
      monthlyIncome: income,
      monthlyExpense: expense,
      monthlyNet: income - expense,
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

  // React parity pure helpers (for UI without DB)
  static Map<String,dynamic> calculateFinancialSummaryPure(List<Account> accounts, List<PlanAllocation> plans) {
    final total = accounts.where((a)=> a.isActive).fold<double>(0,(s,a)=> s + a.initialBalance);
    // Note: for pure calc we use currentBalance if available via calculateAccountBalance, fallback initial
    final allocated = plans.where((p)=> p.status=='active').fold<double>(0,(s,p)=> s+p.currentAmount);
    final safe = (total - allocated).clamp(0, double.infinity).toDouble();
    final pct = total>0 ? (allocated/total*100) : 0;
    return {'totalBalance': total, 'totalAllocatedInPlans': allocated, 'safeToSpend': safe, 'allocatedPercentage': pct.round().clamp(0,100)};
  }

  static double getAccountAllocatedAmountPure(String accountId, List<PlanAllocation> plans, List<PlanAllocationSource> sources) {
    return sources.where((s)=> s.accountId==accountId).fold<double>(0,(a,s)=> a+s.amount);
  }
}
