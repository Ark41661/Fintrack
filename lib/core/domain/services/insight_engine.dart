import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';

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
    final today = DateTime(now.year, now.month, now.day);
    final summary = await _balanceCalc.getFinancialSummary(forMonth: now);

    if (summary.freeCash < 0) {
      insights.add(FinancialInsight(
        message:
            'Uang bebas defisit ${formatCurrency(summary.freeCash.abs())}. Periksa alokasi dana rencana.',
        type: InsightType.danger,
      ));
    } else if (summary.totalBalance > 0 && summary.freeCash < summary.totalBalance * 0.1) {
      insights.add(FinancialInsight(
        message:
            'Uang bebas tipis: ${formatCurrency(summary.freeCash)}. Hati-hati belanja.',
        type: InsightType.warning,
      ));
    }

    final plans = await _db.getAllPlans();
    final funded = plans.where((p) => p.status == PlanStatus.funded).length;
    if (funded > 0) {
      insights.add(FinancialInsight(
        message: '$funded rencana dana telah mencapai target 100% dan siap dicairkan.',
        type: InsightType.success,
      ));
    }

    final overdue = plans.where((p) => p.status == PlanStatus.overdue).length;
    if (overdue > 0) {
      insights.add(FinancialInsight(
        message: '$overdue rencana dana melewati batas deadline.',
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

    // Bandingkan laju harian (daily pace) agar adil di awal bulan.
    final lastMonthDays = lastMonthEnd.difference(lastMonthStart).inDays;
    if (lastExpense > 0 && now.day >= 3 && lastMonthDays > 0) {
      final thisDailyAvg = thisExpense / now.day;
      final lastDailyAvg = lastExpense / lastMonthDays;
      final change = ((thisDailyAvg - lastDailyAvg) / lastDailyAvg * 100);
      if (change.abs() >= 10) {
        final direction = change > 0 ? 'naik' : 'turun';
        insights.add(FinancialInsight(
          message:
              'Laju belanja harian bulan ini $direction ${change.abs().toStringAsFixed(0)}% dibanding bulan lalu.',
          type: change > 0 ? InsightType.warning : InsightType.success,
        ));
      }
    }

    if (summary.freeCash > 0 && thisExpense > 0) {
      final avgDaily = thisExpense / now.day;
      if (avgDaily > 0) {
        final safeDays = (summary.freeCash / avgDaily).floor();
        insights.add(FinancialInsight(
          message: 'Dengan rata-rata belanja harian, uang bebas aman ~$safeDays hari.',
          type: InsightType.info,
        ));
      }
    }

    final categoriesMap = {for (final c in await _db.getAllCategories()) c.id: c.name};
    final budgets = await _db.getBudgetsForMonth(now.month, now.year);
    for (final budget in budgets) {
      final spent = thisMonthTxs
          .where((t) =>
              t.type == TransactionTypes.expense && t.categoryId == budget.categoryId)
          .fold<double>(0, (s, t) => s + t.amount);
      final catName = categoriesMap[budget.categoryId] ?? 'kategori';
      if (spent > budget.amount) {
        insights.add(FinancialInsight(
          message:
              'Budget $catName melebihi batas ${formatCurrency(spent - budget.amount)}.',
          type: InsightType.danger,
        ));
      } else if (budget.amount > 0 && spent >= budget.amount * 0.8) {
        insights.add(FinancialInsight(
          message:
              'Budget $catName sudah terpakai ${(spent / budget.amount * 100).toStringAsFixed(0)}%.',
          type: InsightType.warning,
        ));
      }
    }

    final recurring = await _db.getActiveRecurring();
    for (final r in recurring) {
      final paidThisMonth = thisMonthTxs.any((t) =>
          t.note.contains(r.name) && (t.amount - r.amount).abs() < 0.01);
      if (paidThisMonth) continue;

      final day = r.dayOfMonth.clamp(1, 28);
      var due = DateTime(now.year, now.month, day);
      if (due.isBefore(today)) {
        // Cek apakah jatuh tempo berikutnya berada di awal bulan depan (lintas bulan).
        final nextMonthDue = DateTime(now.year, now.month + 1, day);
        final daysToNext = nextMonthDue.difference(today).inDays;
        if (daysToNext >= 0 && daysToNext <= 3) {
          due = nextMonthDue;
        }
      }
      final daysUntil = due.difference(today).inDays;
      if (daysUntil >= 0 && daysUntil <= 3) {
        final dueLabel = daysUntil == 0 ? 'hari ini' : 'dalam $daysUntil hari';
        insights.add(FinancialInsight(
          message:
              'Tagihan ${r.name} (${formatCurrency(r.amount)}) jatuh tempo $dueLabel.',
          type: InsightType.warning,
        ));
      }
    }

    return insights;
  }
}
