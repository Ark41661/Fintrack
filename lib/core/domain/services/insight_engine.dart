import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';

class FinancialInsight {
  const FinancialInsight({
    required this.message,
    required this.type,
  });

  final String message;
  final InsightType type;
}

enum InsightType { info, warning, success, danger }

class InsightEngine {
  InsightEngine(this._db, this._balanceCalc);

  final AppDatabase _db;
  final BalanceCalculator _balanceCalc;

  Future<List<FinancialInsight>> generateInsights() async {
    final insights = <FinancialInsight>[];
    final now = DateTime.now();
    final summary = await _balanceCalc.getFinancialSummary(forMonth: now);

    if (summary.freeCash < 0) {
      insights.add(FinancialInsight(
        message:
            'Uang bebas defisit ${summary.freeCash.abs().toStringAsFixed(0)}. Periksa alokasi dana.',
        type: InsightType.danger,
      ));
    } else if (summary.freeCash < summary.totalBalance * 0.1) {
      insights.add(FinancialInsight(
        message:
            'Uang bebas tipis: Rp ${summary.freeCash.toStringAsFixed(0)}. Hati-hati belanja.',
        type: InsightType.warning,
      ));
    }

    final plans = await _db.getAllPlans();
    final funded = plans.where((p) => p.status == PlanStatus.funded).length;
    if (funded > 0) {
      insights.add(FinancialInsight(
        message: '$funded rencana dana telah mencapai target 100%.',
        type: InsightType.success,
      ));
    }

    final overdue = plans.where((p) => p.status == PlanStatus.overdue).length;
    if (overdue > 0) {
      insights.add(FinancialInsight(
        message: '$overdue rencana dana terlambat dari deadline.',
        type: InsightType.danger,
      ));
    }

    final lastMonth = DateTime(now.year, now.month - 1);
    final thisMonthStart = DateTime(now.year, now.month);
    final thisMonthEnd = DateTime(now.year, now.month + 1);
    final lastMonthStart = DateTime(lastMonth.year, lastMonth.month);
    final lastMonthEnd = DateTime(lastMonth.year, lastMonth.month + 1);

    final thisMonthTxs = await _db.getTransactionsInRange(thisMonthStart, thisMonthEnd);
    final lastMonthTxs = await _db.getTransactionsInRange(lastMonthStart, lastMonthEnd);

    final thisExpense = thisMonthTxs
        .where((t) => t.type == TransactionTypes.expense)
        .fold<double>(0, (s, t) => s + t.amount);
    final lastExpense = lastMonthTxs
        .where((t) => t.type == TransactionTypes.expense)
        .fold<double>(0, (s, t) => s + t.amount);

    if (lastExpense > 0) {
      final change = ((thisExpense - lastExpense) / lastExpense * 100);
      if (change.abs() >= 10) {
        final direction = change > 0 ? 'naik' : 'turun';
        insights.add(FinancialInsight(
          message:
              'Pengeluaran bulan ini $direction ${change.abs().toStringAsFixed(0)}% vs bulan lalu.',
          type: change > 0 ? InsightType.warning : InsightType.success,
        ));
      }
    }

    if (summary.freeCash > 0 && thisExpense > 0) {
      final dayOfMonth = now.day;
      final avgDaily = thisExpense / dayOfMonth;
      if (avgDaily > 0) {
        final safeDays = (summary.freeCash / avgDaily).floor();
        insights.add(FinancialInsight(
          message: 'Dengan rata-rata belanja harian, uang bebas aman ~$safeDays hari.',
          type: InsightType.info,
        ));
      }
    }

    final budgets = await _db.getBudgetsForMonth(now.month, now.year);
    for (final budget in budgets) {
      final spent = await _balanceCalc.getCategorySpending(
        budget.categoryId,
        now.month,
        now.year,
      );
      if (spent >= budget.amount) {
        final cat = await _db.getCategoryById(budget.categoryId);
        insights.add(FinancialInsight(
          message:
              'Budget ${cat?.name ?? "kategori"} melebihi batas Rp ${(spent - budget.amount).toStringAsFixed(0)}.',
          type: InsightType.danger,
        ));
      } else if (spent >= budget.amount * 0.8) {
        final cat = await _db.getCategoryById(budget.categoryId);
        insights.add(FinancialInsight(
          message:
              'Budget ${cat?.name ?? "kategori"} sudah ${(spent / budget.amount * 100).toStringAsFixed(0)}%.',
          type: InsightType.warning,
        ));
      }
    }

    final recurring = await _db.getActiveRecurring();
    for (final r in recurring) {
      final daysUntil = r.dayOfMonth - now.day;
      if (daysUntil >= 0 && daysUntil <= 3) {
        insights.add(FinancialInsight(
          message:
              'Tagihan ${r.name} Rp ${r.amount.toStringAsFixed(0)} jatuh tempo dalam $daysUntil hari.',
          type: InsightType.warning,
        ));
      }
    }

    return insights;
  }
}
