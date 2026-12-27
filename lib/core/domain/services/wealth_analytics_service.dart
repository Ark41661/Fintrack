import 'dart:math' as math;

import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';
import 'package:fintrack/core/domain/services/category_intelligence_service.dart';

class PeriodDateRange {
  const PeriodDateRange({
    required this.start,
    required this.endExclusive,
    required this.label,
    required this.isPaydayCycle,
  });

  final DateTime start;
  final DateTime endExclusive;
  final String label;
  final bool isPaydayCycle;

  bool contains(DateTime date) =>
      !date.isBefore(start) && date.isBefore(endExclusive);
}

class TagSummary {
  const TagSummary({
    required this.tag,
    required this.totalExpense,
    required this.totalIncome,
    required this.transactions,
  });

  final String tag;
  final double totalExpense;
  final double totalIncome;
  final List<Transaction> transactions;

  int get txCount => transactions.length;
  double get totalVolume => totalExpense + totalIncome;
}

class HealthPillarScore {
  const HealthPillarScore({
    required this.name,
    required this.score,
    required this.maxScore,
    required this.detail,
  });

  final String name;
  final int score;
  final int maxScore;
  final String detail;
}

class FinancialHealthScore {
  const FinancialHealthScore({
    required this.totalScore,
    required this.grade,
    required this.statusLabel,
    required this.pillars,
  });

  final int totalScore;
  final String grade;
  final String statusLabel;
  final List<HealthPillarScore> pillars;
}

enum RunwayRisk { safe, caution, danger }

class CashflowRunwayForecast {
  const CashflowRunwayForecast({
    required this.daysUntilPayday,
    required this.nextPaydayDate,
    required this.currentSafeToSpend,
    required this.avgDailySpend,
    required this.projectedSpendUntilPayday,
    required this.projectedSafeAtPayday,
    required this.safeDailyAllowance,
    required this.risk,
  });

  final int daysUntilPayday;
  final DateTime nextPaydayDate;
  final double currentSafeToSpend;
  final double avgDailySpend;
  final double projectedSpendUntilPayday;
  final double projectedSafeAtPayday;
  final double safeDailyAllowance;
  final RunwayRisk risk;
}

class WealthAnalyticsService {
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

  static const _fullMonths = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  static final _hashtagRegex = RegExp(r'#([A-Za-z0-9_]+)');

  // --- 1. Payday Cycle Period Resolver ---

  static PeriodDateRange resolvePeriodRange({
    required int year,
    required int month, // 1..12
    required bool usePaydayCycle,
    required int paydayOfMonth,
  }) {
    final safePayday = paydayOfMonth.clamp(1, 28);
    if (!usePaydayCycle || safePayday == 1) {
      final start = DateTime(year, month, 1);
      final end = DateTime(year, month + 1, 1);
      return PeriodDateRange(
        start: start,
        endExclusive: end,
        label: '${_fullMonths[month - 1]} $year',
        isPaydayCycle: false,
      );
    }

    // Payday cycle for target month (e.g. payday=25, Dec => 25 Nov .. 24 Dec)
    final start = DateTime(year, month - 1, safePayday);
    final endExclusive = DateTime(year, month, safePayday);
    final endInclusive = endExclusive.subtract(const Duration(days: 1));
    final label =
        '${start.day} ${_shortMonths[start.month - 1]} – ${endInclusive.day} ${_shortMonths[endInclusive.month - 1]} ${endInclusive.year}';

    return PeriodDateRange(
      start: start,
      endExclusive: endExclusive,
      label: label,
      isPaydayCycle: true,
    );
  }

  // --- 2. #Hashtag Extraction & Project/Event Summary ---

  static List<String> extractTags(String note) {
    if (!note.contains('#')) return const [];
    final seen = <String>{};
    final result = <String>[];
    for (final m in _hashtagRegex.allMatches(note)) {
      final raw = m.group(1);
      if (raw == null || raw.isEmpty) continue;
      final normalized = '#${raw.toLowerCase()}';
      if (seen.add(normalized)) {
        result.add(normalized);
      }
    }
    return result;
  }

  static List<TagSummary> summarizeTags(List<Transaction> txs) {
    final map = <String, List<Transaction>>{};
    for (final tx in txs) {
      final tags = extractTags(tx.note);
      for (final tag in tags) {
        map.putIfAbsent(tag, () => []).add(tx);
      }
    }

    final summaries = <TagSummary>[];
    for (final entry in map.entries) {
      double exp = 0;
      double inc = 0;
      for (final tx in entry.value) {
        if (tx.type == TransactionTypes.expense) {
          exp += tx.amount;
        } else if (tx.type == TransactionTypes.income) {
          inc += tx.amount;
        } else if (tx.type == TransactionTypes.transfer && tx.feeAmount > 0) {
          exp += tx.feeAmount;
        }
      }
      summaries.add(TagSummary(
        tag: entry.key,
        totalExpense: exp,
        totalIncome: inc,
        transactions: entry.value,
      ));
    }

    summaries.sort((a, b) => b.totalVolume.compareTo(a.totalVolume));
    return summaries;
  }

  // --- 3. Cashflow Runway Forecast until Next Payday ---

  static CashflowRunwayForecast calculateRunway({
    required FinancialSummary summary,
    required List<Transaction> allTransactions,
    required int paydayOfMonth,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final safePayday = paydayOfMonth.clamp(1, 28);

    DateTime nextPayday = DateTime(today.year, today.month, safePayday);
    if (!nextPayday.isAfter(today)) {
      nextPayday = DateTime(today.year, today.month + 1, safePayday);
    }
    final daysUntilPayday =
        math.max(1, nextPayday.difference(today).inDays);

    // Compute average daily spend over current cycle or last 14 days (whichever gives reliable signal)
    final prevPayday = DateTime(nextPayday.year, nextPayday.month - 1, safePayday);
    final daysElapsedInCycle =
        math.max(1, today.difference(prevPayday).inDays + 1);

    double cycleSpend = 0;
    for (final tx in allTransactions) {
      if (tx.date.isBefore(prevPayday) || tx.date.isAfter(now)) continue;
      if (tx.type == TransactionTypes.expense) {
        cycleSpend += tx.amount;
      } else if (tx.type == TransactionTypes.transfer && tx.feeAmount > 0) {
        cycleSpend += tx.feeAmount;
      }
    }

    final avgDailySpend = cycleSpend / daysElapsedInCycle;
    final projectedSpend = avgDailySpend * daysUntilPayday;
    final currentSafe = summary.trueFreeCash;
    final projectedAtPayday = currentSafe - projectedSpend;
    final safeDaily =
        currentSafe > 0 ? currentSafe / daysUntilPayday : 0.0;

    final RunwayRisk risk;
    if (currentSafe <= 0 || projectedAtPayday < 0) {
      risk = RunwayRisk.danger;
    } else if (avgDailySpend > safeDaily * 0.85 && avgDailySpend > 0) {
      risk = RunwayRisk.caution;
    } else {
      risk = RunwayRisk.safe;
    }

    return CashflowRunwayForecast(
      daysUntilPayday: daysUntilPayday,
      nextPaydayDate: nextPayday,
      currentSafeToSpend: currentSafe,
      avgDailySpend: avgDailySpend,
      projectedSpendUntilPayday: projectedSpend,
      projectedSafeAtPayday: projectedAtPayday,
      safeDailyAllowance: safeDaily,
      risk: risk,
    );
  }

  // --- 4. Financial Health Score (0-100) ---

  static FinancialHealthScore calculateHealthScore({
    required FinancialSummary summary,
    required Rule503020Summary rule503020,
    required int targetSavingsRatePct,
    SpendingPace? spendingPace,
  }) {
    // Pillar 1: Savings Rate (max 30)
    final inc = rule503020.totalIncome;
    final exp = rule503020.totalExpense;
    final savingsRate = inc > 0 ? ((inc - exp) / inc * 100) : 0.0;
    final target = math.max(5, targetSavingsRatePct);
    int savingsPts;
    if (inc <= 0) {
      savingsPts = exp == 0 ? 15 : 10;
    } else if (savingsRate >= target) {
      savingsPts = 30;
    } else if (savingsRate > 0) {
      savingsPts = (savingsRate / target * 30).round().clamp(5, 29);
    } else {
      savingsPts = 0;
    }

    // Pillar 2: 50/30/20 Balance (max 25)
    int rulePts = 12;
    if (rule503020.hasData) {
      final wantsOver = math.max(0.0, rule503020.wantsPct - 30.0);
      final needsOver = math.max(0.0, rule503020.needsPct - 55.0);
      final penalty = (wantsOver * 0.6 + needsOver * 0.4).round();
      rulePts = (25 - penalty).clamp(0, 25);
    }

    // Pillar 3: Safe-to-Spend Liquidity (max 25)
    int liquidityPts;
    if (summary.totalBalance <= 0) {
      liquidityPts = 5;
    } else if (summary.trueFreeCash < 0) {
      liquidityPts = 0;
    } else {
      final ratio = summary.trueFreeCash / summary.totalBalance;
      liquidityPts = ratio >= 0.25 ? 25 : (ratio / 0.25 * 25).round().clamp(5, 24);
    }

    // Pillar 4: Budget Discipline (max 20)
    int budgetPts = 14;
    if (spendingPace != null && spendingPace.hasBudget) {
      if (spendingPace.spentRatio <= 1.0 && spendingPace.deltaAmount >= 0) {
        budgetPts = 20;
      } else if (spendingPace.spentRatio <= 1.0) {
        budgetPts = 14;
      } else {
        budgetPts = 6;
      }
    }

    final total = (savingsPts + rulePts + liquidityPts + budgetPts).clamp(0, 100);
    final (String grade, String label) = total >= 90
        ? ('S', 'Sangat Prima')
        : total >= 80
            ? ('A', 'Sehat & Terkendali')
            : total >= 65
                ? ('B', 'Cukup Baik')
                : total >= 50
                    ? ('C', 'Perlu Perhatian')
                    : ('D', 'Waspada Arus Kas');

    return FinancialHealthScore(
      totalScore: total,
      grade: grade,
      statusLabel: label,
      pillars: [
        HealthPillarScore(
          name: 'Savings Rate',
          score: savingsPts,
          maxScore: 30,
          detail: inc > 0 ? '${savingsRate.toStringAsFixed(0)}% (Target $target%)' : 'Belum ada pemasukan',
        ),
        HealthPillarScore(
          name: 'Rasio 50/30/20',
          score: rulePts,
          maxScore: 25,
          detail: 'Keinginan ${rule503020.wantsPct.toStringAsFixed(0)}% (Ideal ≤30%)',
        ),
        HealthPillarScore(
          name: 'Likuiditas Aman',
          score: liquidityPts,
          maxScore: 25,
          detail: summary.trueFreeCash >= 0 ? 'Safe-to-Spend positif' : 'Defisit tagihan/rencana',
        ),
        HealthPillarScore(
          name: 'Disiplin Budget',
          score: budgetPts,
          maxScore: 20,
          detail: (spendingPace != null && spendingPace.hasBudget)
              ? (spendingPace.deltaAmount >= 0 ? 'Sesuai jalur' : 'Di atas jadwal')
              : 'Belum pasang budget',
        ),
      ],
    );
  }
}
