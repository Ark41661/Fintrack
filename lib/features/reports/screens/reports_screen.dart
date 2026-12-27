import 'dart:math' as math;

import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';
import 'package:fintrack/core/domain/services/category_intelligence_service.dart';
import 'package:fintrack/core/domain/services/wealth_analytics_service.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:fintrack/features/reports/widgets/category_deep_dive_sheet.dart';
import 'package:fintrack/features/transactions/widgets/transaction_detail_modal.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

const _monthNames = [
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

const _shortMonthNames = [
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

enum _ChartMode { cashflow, netWorth }

/// Analitik & Kekayaan bergaya Copilot Money + Mercury.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  int _selectedMonth = DateTime.now().month - 1;
  int _selectedYear = DateTime.now().year;
  bool _isAllMonths = false;
  _ChartMode _chartMode = _ChartMode.cashflow;
  String _search = '';
  bool _exporting = false;

  void _prevMonth() => setState(() {
        HapticFeedback.selectionClick();
        _isAllMonths = false;
        if (_selectedMonth == 0) {
          _selectedMonth = 11;
          _selectedYear--;
        } else {
          _selectedMonth--;
        }
      });

  void _nextMonth() => setState(() {
        HapticFeedback.selectionClick();
        _isAllMonths = false;
        if (_selectedMonth == 11) {
          _selectedMonth = 0;
          _selectedYear++;
        } else {
          _selectedMonth++;
        }
      });

  double _incomeAmount(Transaction tx) {
    if (tx.type == TransactionTypes.income) return tx.amount;
    if (tx.type == TransactionTypes.adjustment && tx.amount > 0) return tx.amount;
    return 0;
  }

  double _expenseAmount(Transaction tx) {
    if (tx.type == TransactionTypes.expense) return tx.amount;
    if (tx.type == TransactionTypes.transfer) return tx.feeAmount;
    if (tx.type == TransactionTypes.adjustment && tx.amount < 0) return tx.amount.abs();
    return 0;
  }

  Future<void> _exportCsv(PeriodDateRange? range) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final period =
          range == null ? 'Semua-Periode' : range.label.replaceAll(' ', '-');
      final path = await ref.read(exportImportServiceProvider).exportTransactionsCsv(
            start: range?.start,
            end: range?.endExclusive,
            fileSuffix: period,
          );
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path)], text: 'Laporan CSV FinTrack $period'),
      );
      HapticFeedback.lightImpact();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal ekspor CSV: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportPdf(PeriodDateRange? range) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final periodLabel = range?.label ?? 'Semua Periode';
      final fileSuffix =
          range == null ? 'Semua-Periode' : range.label.replaceAll(' ', '-');
      final path = await ref.read(pdfReportServiceProvider).exportMonthlyStatementPdf(
            periodLabel: periodLabel,
            fileSuffix: fileSuffix,
            start: range?.start,
            end: range?.endExclusive,
          );
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path)], text: 'FinTrack e-Statement $periodLabel'),
      );
      HapticFeedback.mediumImpact();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal ekspor PDF: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportExcel(PeriodDateRange? range) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final periodLabel = range?.label ?? 'Semua Periode';
      final fileSuffix =
          range == null ? 'Semua-Periode' : range.label.replaceAll(' ', '-');
      final path = await ref.read(excelExportServiceProvider).exportWorkbookFile(
            periodLabel: periodLabel,
            fileSuffix: fileSuffix,
            start: range?.start,
            end: range?.endExclusive,
          );
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path)], text: 'FinTrack Excel $periodLabel'),
      );
      HapticFeedback.mediumImpact();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal ekspor Excel: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  List<_ChartPoint> _buildCashflowData(List<Transaction> periodTxs) {
    if (_isAllMonths) {
      final now = DateTime.now();
      final buckets = <String, _ChartPoint>{};
      final keys = <String>[];
      for (var i = 5; i >= 0; i--) {
        final d = DateTime(now.year, now.month - i, 1);
        final key = '${d.year}-${d.month}';
        keys.add(key);
        buckets[key] = _ChartPoint(
          label: _shortMonthNames[d.month - 1],
          income: 0,
          expense: 0,
        );
      }
      for (final tx in periodTxs) {
        final key = '${tx.date.year}-${tx.date.month}';
        final cur = buckets[key];
        if (cur != null) {
          buckets[key] = _ChartPoint(
            label: cur.label,
            income: cur.income + _incomeAmount(tx),
            expense: cur.expense + _expenseAmount(tx),
          );
        }
      }
      return keys.map((k) => buckets[k]!).toList();
    }

    final incomes = List<double>.filled(4, 0);
    final expenses = List<double>.filled(4, 0);
    for (final tx in periodTxs) {
      final weekIdx = ((tx.date.day - 1) ~/ 7).clamp(0, 3);
      incomes[weekIdx] += _incomeAmount(tx);
      expenses[weekIdx] += _expenseAmount(tx);
    }
    return List.generate(
      4,
      (i) => _ChartPoint(label: 'Mgg ${i + 1}', income: incomes[i], expense: expenses[i]),
    );
  }

  String _formatAxis(double value) {
    if (value == 0) return '0';
    final abs = value.abs();
    final prefix = value < 0 ? '-' : '';
    if (abs >= 1000000000) return '$prefix${(abs / 1000000000).toStringAsFixed(1)}M';
    if (abs >= 1000000) {
      return '$prefix${(abs / 1000000).toStringAsFixed(1).replaceAll('.0', '')}jt';
    }
    if (abs >= 1000) return '$prefix${(abs / 1000).toStringAsFixed(0)}rb';
    return '$prefix${abs.toStringAsFixed(0)}';
  }

  @override
  Widget build(BuildContext context) {
    final visible = ref.watch(balanceVisibleProvider);
    final allTxsAsync = ref.watch(transactionsProvider);
    final categories = ref.watch(allCategoriesProvider).valueOrNull ?? <Category>[];
    final accounts = ref.watch(allAccountsProvider).valueOrNull ?? <Account>[];
    final netWorthPoints = ref.watch(netWorthHistoryProvider).valueOrNull ?? <NetWorthPoint>[];
    final pace = ref.watch(spendingPaceProvider).valueOrNull;
    final summary = ref.watch(financialSummaryProvider).valueOrNull;
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final usePaydayCycle = ref.watch(reportPaydayCycleProvider);
    final paydayDay = profile?.paydayOfMonth ?? 25;
    final targetSavingsPct = profile?.savingsTargetPct ?? 20;
    final bucketOverrides = ref.watch(category503020TagsProvider).valueOrNull ?? {};
    final catIntel = ref.watch(categoryIntelligenceServiceProvider);

    final PeriodDateRange? activeRange = _isAllMonths
        ? null
        : WealthAnalyticsService.resolvePeriodRange(
            year: _selectedYear,
            month: _selectedMonth + 1,
            usePaydayCycle: usePaydayCycle,
            paydayOfMonth: paydayDay,
          );

    final categoriesById = {for (final c in categories) c.id: c};
    final accountsById = {for (final a in accounts) a.id: a};
    final secondary = AppTheme.secondaryText(context);

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        title: const Text('Analitik'),
        actions: [
          if (_exporting)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            PopupMenuButton<String>(
              tooltip: 'Ekspor Laporan',
              onSelected: (v) {
                if (v == 'pdf') _exportPdf(activeRange);
                if (v == 'xlsx') _exportExcel(activeRange);
                if (v == 'csv') _exportCsv(activeRange);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'pdf',
                  child: Row(
                    children: [
                      Icon(LucideIcons.fileText, size: 16),
                      SizedBox(width: 10),
                      Text('Ekspor PDF (e-Statement)'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'xlsx',
                  child: Row(
                    children: [
                      Icon(LucideIcons.fileSpreadsheet, size: 16),
                      SizedBox(width: 10),
                      Text('Ekspor Excel (.xlsx) Multi-Sheet'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'csv',
                  child: Row(
                    children: [
                      Icon(LucideIcons.download, size: 16),
                      SizedBox(width: 10),
                      Text('Ekspor CSV Mentah'),
                    ],
                  ),
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.download, size: 17),
                    const SizedBox(width: 5),
                    const Text('Ekspor', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(width: 2),
                    Icon(LucideIcons.chevronDown, size: 14, color: secondary),
                  ],
                ),
              ),
            ),
        ],
      ),
      body: allTxsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (allTxs) {
          final periodTxs = activeRange == null
              ? allTxs
              : allTxs.where((tx) => activeRange.contains(tx.date)).toList();

          final totalIncome = periodTxs.fold<double>(0, (s, t) => s + _incomeAmount(t));
          final totalExpense = periodTxs.fold<double>(0, (s, t) => s + _expenseAmount(t));
          final net = totalIncome - totalExpense;
          final savingsRate = totalIncome > 0 ? (net / totalIncome * 100) : 0.0;

          final cashflowData = _buildCashflowData(periodTxs);
          final maxCashY = cashflowData.fold<double>(
            0,
            (m, pt) => math.max(m, math.max(pt.income, pt.expense)),
          );

          // Donut sorted descending + Lainnya
          final expenseByCat = <String, double>{};
          for (final t in periodTxs) {
            if (t.type == TransactionTypes.expense) {
              final k = t.categoryId ?? '_none';
              expenseByCat[k] = (expenseByCat[k] ?? 0) + t.amount;
            }
          }
          final sortedPie = expenseByCat.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
          final pieItems = <_PieItem>[];
          for (final e in sortedPie.take(4)) {
            final cat = categoriesById[e.key];
            pieItems.add(_PieItem(
              name: cat?.name ?? 'Lain-lain',
              value: e.value,
              color: cat != null ? Color(cat.color) : AppTheme.sky,
              category: cat,
            ));
          }
          if (sortedPie.length > 4) {
            final rest = sortedPie.skip(4).fold<double>(0, (s, e) => s + e.value);
            if (rest > 0) {
              pieItems.add(_PieItem(
                name: 'Lainnya (${sortedPie.length - 4})',
                value: rest,
                color: const Color(0xFF94A3B8),
              ));
            }
          }
          final totalPie = sortedPie.fold<double>(0, (s, e) => s + e.value);
          final rule503020 = catIntel.calculate503020(
            transactions: periodTxs,
            categories: categories,
            overrides: bucketOverrides,
          );
          final tagSummaries = WealthAnalyticsService.summarizeTags(periodTxs);
          final runway = summary == null
              ? null
              : WealthAnalyticsService.calculateRunway(
                  summary: summary,
                  allTransactions: allTxs,
                  paydayOfMonth: paydayDay,
                );
          final healthScore = summary == null
              ? null
              : WealthAnalyticsService.calculateHealthScore(
                  summary: summary,
                  rule503020: rule503020,
                  targetSavingsRatePct: targetSavingsPct,
                  spendingPace: pace,
                );

          final q = _search.trim().toLowerCase();
          final filteredTxs = periodTxs.where((tx) {
            if (q.isEmpty) return true;
            return tx.note.toLowerCase().contains(q) ||
                (categoriesById[tx.categoryId]?.name.toLowerCase() ?? '').contains(q) ||
                (accountsById[tx.accountId]?.name.toLowerCase() ?? '').contains(q);
          }).toList();

          return RefreshIndicator(
            onRefresh: () async => invalidateFinancialData(ref),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
              children: [
                // Period Picker Bar
                ObsidianCard(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  borderRadius: 18,
                  child: Row(
                    children: [
                      if (!_isAllMonths) ...[
                        IconButton(
                          onPressed: _prevMonth,
                          icon: const Icon(LucideIcons.chevronLeft, size: 19),
                          visualDensity: VisualDensity.compact,
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                activeRange?.label ??
                                    '${_monthNames[_selectedMonth]} $_selectedYear',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${periodTxs.length} transaksi${activeRange?.isPaydayCycle == true ? ' • Siklus Gajian' : ''}',
                                style: TextStyle(fontSize: 11, color: secondary),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: _nextMonth,
                          icon: const Icon(LucideIcons.chevronRight, size: 19),
                          visualDensity: VisualDensity.compact,
                        ),
                      ] else
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Text(
                              'Semua Periode (${periodTxs.length} transaksi)',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _isAllMonths = !_isAllMonths);
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: _isAllMonths
                                ? AppTheme.accentPrimary(context)
                                : AppTheme.subtleFill(context),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _isAllMonths ? 'Per Bulan' : 'Semua',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _isAllMonths
                                  ? AppTheme.accentOnPrimary(context)
                                  : secondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Period Mode Toggle: Kalender vs Siklus Gajian (Tgl X)
                if (!_isAllMonths && paydayDay > 1) ...[
                  const SizedBox(height: 8),
                  PillSegmentedBar<bool>(
                    items: [
                      const (value: false, label: 'Bulan Kalender (Tgl 1)'),
                      (value: true, label: 'Siklus Gajian (Tgl $paydayDay)'),
                    ],
                    selected: usePaydayCycle,
                    onSelect: (v) {
                      HapticFeedback.selectionClick();
                      ref.read(reportPaydayCycleProvider.notifier).state = v;
                    },
                  ),
                ],
                const SizedBox(height: 12),
                // 3 KPI Summary Row
                Row(
                  children: [
                    Expanded(
                      child: ObsidianCard(
                        padding: const EdgeInsets.all(14),
                        borderRadius: 18,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Pemasukan', style: TextStyle(fontSize: 11, color: secondary)),
                            const SizedBox(height: 4),
                            Text(
                              visible ? formatCompactCurrency(totalIncome) : '••••',
                              style: AppTheme.moneyStyle(
                                context,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.emerald,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ObsidianCard(
                        padding: const EdgeInsets.all(14),
                        borderRadius: 18,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Pengeluaran', style: TextStyle(fontSize: 11, color: secondary)),
                            const SizedBox(height: 4),
                            Text(
                              visible ? formatCompactCurrency(totalExpense) : '••••',
                              style: AppTheme.moneyStyle(
                                context,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.rose,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ObsidianCard(
                        padding: const EdgeInsets.all(14),
                        borderRadius: 18,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Savings Rate', style: TextStyle(fontSize: 11, color: secondary)),
                            const SizedBox(height: 4),
                            Text(
                              totalIncome > 0
                                  ? '${savingsRate.toStringAsFixed(0)}%'
                                  : '—',
                              style: AppTheme.moneyStyle(
                                context,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: savingsRate >= 20
                                    ? AppTheme.emerald
                                    : savingsRate >= 0
                                        ? AppTheme.amber
                                        : AppTheme.rose,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (healthScore != null) ...[
                  const SizedBox(height: 12),
                  _HealthScoreCard(score: healthScore),
                ],
                if (runway != null) ...[
                  const SizedBox(height: 12),
                  _RunwayForecastCard(runway: runway, visible: visible),
                ],
                // Copilot-style Spending Pace Card (for current month when budgets exist)
                if (pace != null && pace.hasBudget) ...[
                  const SizedBox(height: 12),
                  _SpendingPaceCard(pace: pace, visible: visible),
                ],
                if (rule503020.hasData) ...[
                  const SizedBox(height: 12),
                  _Rule503020Card(summary: rule503020, visible: visible),
                ],
                const SizedBox(height: 12),
                _TagTrackerCard(
                  tags: tagSummaries,
                  visible: visible,
                  accountsById: accountsById,
                ),
                const SizedBox(height: 14),
                // Chart Mode Switcher: Arus Kas vs Kekayaan Bersih (Net Worth)
                ObsidianCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PillSegmentedBar<_ChartMode>(
                        items: const [
                          (value: _ChartMode.cashflow, label: 'Tren Arus Kas'),
                          (value: _ChartMode.netWorth, label: 'Kekayaan Bersih'),
                        ],
                        selected: _chartMode,
                        onSelect: (m) => setState(() => _chartMode = m),
                      ),
                      const SizedBox(height: 16),
                      if (_chartMode == _ChartMode.cashflow)
                        _buildCashflowChart(cashflowData, maxCashY, visible, secondary)
                      else
                        _buildNetWorthChart(netWorthPoints, visible, secondary),
                    ],
                  ),
                ),
                if (pieItems.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  ObsidianCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Distribusi Pengeluaran',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                            ),
                            Text(
                              'Ketuk kategori untuk detail',
                              style: TextStyle(fontSize: 10, color: secondary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            SizedBox(
                              width: 116,
                              height: 116,
                              child: PieChart(
                                PieChartData(
                                  sectionsSpace: 3,
                                  centerSpaceRadius: 34,
                                  sections: pieItems
                                      .map((e) => PieChartSectionData(
                                            value: e.value,
                                            color: e.color,
                                            radius: 20,
                                            title: '',
                                          ))
                                      .toList(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                children: pieItems.map((e) {
                                  final pct = totalPie > 0
                                      ? (e.value / totalPie * 100).round()
                                      : 0;
                                  return InkWell(
                                    onTap: e.category == null
                                        ? null
                                        : () {
                                            HapticFeedback.selectionClick();
                                            showCategoryDeepDiveSheet(
                                              context,
                                              ref,
                                              category: e.category!,
                                              year: _selectedYear,
                                              month: _selectedMonth + 1,
                                            );
                                          },
                                    borderRadius: BorderRadius.circular(8),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 4),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 10,
                                            height: 10,
                                            decoration: BoxDecoration(
                                              color: e.color,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              e.name,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          Text(
                                            visible ? '$pct% • ${formatCompactCurrency(e.value)}' : '$pct%',
                                            style: AppTheme.moneyStyle(
                                              context,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: secondary,
                                            ),
                                          ),
                                          if (e.category != null) ...[
                                            const SizedBox(width: 2),
                                            Icon(LucideIcons.chevronRight,
                                                size: 13, color: secondary),
                                          ],
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: const InputDecoration(
                    hintText: 'Cari transaksi pada periode ini...',
                    prefixIcon: Icon(LucideIcons.search, size: 18),
                  ),
                ),
                const SizedBox(height: 10),
                if (filteredTxs.isEmpty)
                  ObsidianCard(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Text(
                        'Tidak ada transaksi di periode ini',
                        style: TextStyle(fontSize: 12, color: secondary),
                      ),
                    ),
                  )
                else
                  ObsidianCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        for (var i = 0; i < filteredTxs.length; i++) ...[
                          if (i > 0) const Divider(indent: 16, endIndent: 16),
                          _ReportTxRow(
                            tx: filteredTxs[i],
                            visible: visible,
                            accountName: accountsById[filteredTxs[i].accountId]?.name ?? 'Rekening',
                            categoryName: categoriesById[filteredTxs[i].categoryId]?.name,
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildCashflowChart(
    List<_ChartPoint> data,
    double maxYRaw,
    bool visible,
    Color secondary,
  ) {
    if (maxYRaw <= 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Center(
          child: Text(
            'Belum ada data arus kas pada periode ini',
            style: TextStyle(fontSize: 12, color: secondary),
          ),
        ),
      );
    }
    final maxY = maxYRaw * 1.2;
    final interval = maxY / 4;

    return SizedBox(
      height: 180,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: maxY,
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipItems: (spots) => spots.map((s) {
                final isInc = s.barIndex == 0;
                return LineTooltipItem(
                  '${isInc ? 'Masuk' : 'Keluar'}: ${visible ? formatCompactCurrency(s.y) : '••••'}',
                  TextStyle(
                    color: isInc ? AppTheme.emeraldBright : const Color(0xFFFDA4AF),
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                );
              }).toList(),
            ),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: interval,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: AppTheme.hairline(context), strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                interval: interval,
                getTitlesWidget: (v, _) => Text(
                  visible ? _formatAxis(v) : '••',
                  style: TextStyle(fontSize: 10, color: secondary),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 1,
                getTitlesWidget: (v, _) {
                  final i = v.toInt();
                  if (i < 0 || i >= data.length) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      data[i].label,
                      style: TextStyle(fontSize: 10, color: secondary),
                    ),
                  );
                },
              ),
            ),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: List.generate(data.length, (i) => FlSpot(i.toDouble(), data[i].income)),
              isCurved: true,
              preventCurveOverShooting: true,
              color: AppTheme.emerald,
              barWidth: 2.5,
              dotData: const FlDotData(show: true),
              belowBarData: BarAreaData(
                show: true,
                color: AppTheme.emerald.withValues(alpha: 0.12),
              ),
            ),
            LineChartBarData(
              spots: List.generate(data.length, (i) => FlSpot(i.toDouble(), data[i].expense)),
              isCurved: true,
              preventCurveOverShooting: true,
              color: AppTheme.rose,
              barWidth: 2.5,
              dotData: const FlDotData(show: true),
              belowBarData: BarAreaData(
                show: true,
                color: AppTheme.rose.withValues(alpha: 0.10),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNetWorthChart(
    List<NetWorthPoint> points,
    bool visible,
    Color secondary,
  ) {
    if (points.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Center(
          child: Text('Belum ada data kekayaan bersih', style: TextStyle(color: secondary)),
        ),
      );
    }

    final minVal = points.map((e) => e.netWorth).reduce(math.min);
    final maxVal = points.map((e) => e.netWorth).reduce(math.max);
    final minY = math.min(0.0, minVal * 1.1);
    final maxY = maxVal > 0 ? maxVal * 1.15 : 1000000.0;
    final range = (maxY - minY).abs();
    final interval = range > 0 ? range / 4 : 250000.0;

    return SizedBox(
      height: 180,
      child: LineChart(
        LineChartData(
          minY: minY,
          maxY: maxY,
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipItems: (spots) => spots.map((s) {
                return LineTooltipItem(
                  'Net Worth: ${visible ? formatCompactCurrency(s.y) : '••••'}',
                  const TextStyle(
                    color: AppTheme.emeraldBright,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                );
              }).toList(),
            ),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: interval,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: AppTheme.hairline(context), strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 46,
                interval: interval,
                getTitlesWidget: (v, _) => Text(
                  visible ? _formatAxis(v) : '••',
                  style: TextStyle(fontSize: 10, color: secondary),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 1,
                getTitlesWidget: (v, _) {
                  final i = v.toInt();
                  if (i < 0 || i >= points.length) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      points[i].label,
                      style: TextStyle(fontSize: 10, color: secondary),
                    ),
                  );
                },
              ),
            ),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: List.generate(
                points.length,
                (i) => FlSpot(i.toDouble(), points[i].netWorth),
              ),
              isCurved: true,
              preventCurveOverShooting: true,
              color: AppTheme.emerald,
              barWidth: 3,
              dotData: const FlDotData(show: true),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppTheme.emerald.withValues(alpha: 0.25),
                    AppTheme.emerald.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpendingPaceCard extends StatelessWidget {
  const _SpendingPaceCard({required this.pace, required this.visible});
  final SpendingPace pace;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final onTrack = pace.deltaAmount >= 0;
    final col = onTrack ? AppTheme.emerald : AppTheme.rose;
    final secondary = AppTheme.secondaryText(context);

    return ObsidianCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                onTrack ? LucideIcons.flame : LucideIcons.trendingUp,
                size: 17,
                color: col,
              ),
              const SizedBox(width: 8),
              const Text(
                'Laju Belanja (Spending Pace)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              Text(
                'Hari ${pace.daysElapsed}/${pace.daysInMonth}',
                style: TextStyle(fontSize: 11, color: secondary, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            onTrack
                ? 'Lebih hemat ${visible ? formatCurrency(pace.deltaAmount) : '••••'} dari jadwal anggaran bulan ini.'
                : 'Lebih cepat ${visible ? formatCurrency(pace.deltaAmount.abs()) : '••••'} dari batas ideal hari ini.',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: col),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final markerLeft = (constraints.maxWidth * pace.elapsedRatio)
                  .clamp(2.0, constraints.maxWidth - 4.0);
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: pace.spentRatio.clamp(0.0, 1.0),
                      minHeight: 10,
                      backgroundColor: AppTheme.subtleFill(context),
                      valueColor: AlwaysStoppedAnimation(col),
                    ),
                  ),
                  Positioned(
                    left: markerLeft,
                    top: -3,
                    bottom: -3,
                    child: Container(
                      width: 2.5,
                      decoration: BoxDecoration(
                        color: AppTheme.primaryText(context),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Terpakai ${(pace.spentRatio * 100).round()}% dari budget',
                style: TextStyle(fontSize: 11, color: secondary),
              ),
              Text(
                'Garis ideal ${(pace.elapsedRatio * 100).round()}%',
                style: TextStyle(fontSize: 11, color: secondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReportTxRow extends ConsumerWidget {
  const _ReportTxRow({
    required this.tx,
    required this.visible,
    required this.accountName,
    this.categoryName,
  });

  final Transaction tx;
  final bool visible;
  final String accountName;
  final String? categoryName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isIncome = tx.type == TransactionTypes.income ||
        (tx.type == TransactionTypes.adjustment && tx.amount > 0);
    final isTransfer = tx.type == TransactionTypes.transfer;
    final secondary = AppTheme.secondaryText(context);
    final sign = isTransfer ? '' : (isIncome ? '+' : '-');
    final title = tx.note.isNotEmpty
        ? tx.note
        : (categoryName ?? TransactionTypes.label(tx.type));

    return InkWell(
      onTap: () => showTransactionDetailModal(context, ref, tx),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '$accountName • ${groupedDateLabel(tx.date)}',
                    style: TextStyle(fontSize: 11, color: secondary),
                  ),
                ],
              ),
            ),
            Text(
              visible ? '$sign${formatCurrency(tx.amount.abs())}' : '••••',
              style: AppTheme.moneyStyle(
                context,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isIncome
                    ? AppTheme.emerald
                    : isTransfer
                        ? AppTheme.sky
                        : AppTheme.primaryText(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartPoint {
  const _ChartPoint({
    required this.label,
    required this.income,
    required this.expense,
  });
  final String label;
  final double income;
  final double expense;
}

class _PieItem {
  const _PieItem({
    required this.name,
    required this.value,
    required this.color,
    this.category,
  });
  final String name;
  final double value;
  final Color color;
  final Category? category;
}

class _Rule503020Card extends StatelessWidget {
  const _Rule503020Card({required this.summary, required this.visible});
  final Rule503020Summary summary;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.secondaryText(context);
    final nFlex = summary.needsPct.round().clamp(0, 100);
    final wFlex = summary.wantsPct.round().clamp(0, 100);
    final sFlex = summary.savingsPct.round().clamp(0, 100);

    return ObsidianCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.chartPie, size: 17, color: AppTheme.emerald),
              const SizedBox(width: 8),
              const Text(
                'Rasio Kesehatan 50 / 30 / 20',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              Text(
                summary.basisIsIncome ? 'vs Pemasukan' : 'vs Pengeluaran',
                style: TextStyle(fontSize: 10, color: secondary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 9,
              child: (nFlex + wFlex + sFlex) > 0
                  ? Row(
                      children: [
                        if (nFlex > 0)
                          Expanded(flex: nFlex, child: Container(color: AppTheme.sky)),
                        if (wFlex > 0)
                          Expanded(flex: wFlex, child: Container(color: AppTheme.amber)),
                        if (sFlex > 0)
                          Expanded(flex: sFlex, child: Container(color: AppTheme.emerald)),
                      ],
                    )
                  : Container(color: AppTheme.subtleFill(context)),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _bucketCol(
                context,
                label: 'Kebutuhan',
                ideal: 'Ideal 50%',
                pct: summary.needsPct,
                amount: summary.needsAmount,
                color: AppTheme.sky,
                visible: visible,
              ),
              _bucketCol(
                context,
                label: 'Keinginan',
                ideal: 'Ideal 30%',
                pct: summary.wantsPct,
                amount: summary.wantsAmount,
                color: AppTheme.amber,
                visible: visible,
              ),
              _bucketCol(
                context,
                label: 'Tabungan',
                ideal: 'Ideal 20%',
                pct: summary.savingsPct,
                amount: summary.savingsAmount,
                color: AppTheme.emerald,
                visible: visible,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bucketCol(
    BuildContext context, {
    required String label,
    required String ideal,
    required double pct,
    required double amount,
    required Color color,
    required bool visible,
  }) {
    final secondary = AppTheme.secondaryText(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            '${pct.toStringAsFixed(0)}%',
            style: AppTheme.moneyStyle(
              context,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          Text(
            visible ? formatCompactCurrency(amount) : '••••',
            style: AppTheme.moneyStyle(
              context,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: secondary,
            ),
          ),
          Text(ideal, style: TextStyle(fontSize: 9, color: secondary)),
        ],
      ),
    );
  }
}

class _HealthScoreCard extends StatelessWidget {
  const _HealthScoreCard({required this.score});
  final FinancialHealthScore score;

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.secondaryText(context);
    final Color gradeColor = score.totalScore >= 80
        ? AppTheme.emerald
        : score.totalScore >= 65
            ? AppTheme.sky
            : score.totalScore >= 50
                ? AppTheme.amber
                : AppTheme.rose;

    return ObsidianCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: gradeColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: gradeColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  score.grade,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: gradeColor,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Skor Kesehatan Finansial',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      score.statusLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: gradeColor,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${score.totalScore}/100',
                style: AppTheme.moneyStyle(
                  context,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: gradeColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: score.pillars.map((p) {
              return Container(
                width: (MediaQuery.of(context).size.width - 74) / 2,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.subtleFill(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            p.name,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          '${p.score}/${p.maxScore}',
                          style: AppTheme.moneyStyle(
                            context,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: gradeColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      p.detail,
                      style: TextStyle(fontSize: 10, color: secondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _RunwayForecastCard extends StatelessWidget {
  const _RunwayForecastCard({required this.runway, required this.visible});
  final CashflowRunwayForecast runway;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.secondaryText(context);
    final Color riskColor = switch (runway.risk) {
      RunwayRisk.safe => AppTheme.emerald,
      RunwayRisk.caution => AppTheme.amber,
      RunwayRisk.danger => AppTheme.rose,
    };
    final String riskHeadline = switch (runway.risk) {
      RunwayRisk.safe => 'Aman sampai gajian berikutnya ✓',
      RunwayRisk.caution => 'Jaga ritme belanja harian',
      RunwayRisk.danger => 'Berisiko defisit sebelum gajian!',
    };

    return ObsidianCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.trendingUp, size: 17, color: riskColor),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Prediksi Cashflow (Runway)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: riskColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'H-${runway.daysUntilPayday} Gajian',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: riskColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            riskHeadline,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: riskColor),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.subtleFill(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Jatah Harian Aman',
                          style: TextStyle(fontSize: 10, color: secondary)),
                      const SizedBox(height: 3),
                      Text(
                        visible
                            ? '${formatCompactCurrency(runway.safeDailyAllowance)}/hr'
                            : '••••',
                        style: AppTheme.moneyStyle(
                          context,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.emerald,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.subtleFill(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Estimasi Sisa Gajian',
                          style: TextStyle(fontSize: 10, color: secondary)),
                      const SizedBox(height: 3),
                      Text(
                        visible
                            ? formatCompactCurrency(runway.projectedSafeAtPayday)
                            : '••••',
                        style: AppTheme.moneyStyle(
                          context,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: runway.projectedSafeAtPayday >= 0
                              ? AppTheme.primaryText(context)
                              : AppTheme.rose,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TagTrackerCard extends ConsumerWidget {
  const _TagTrackerCard({
    required this.tags,
    required this.visible,
    required this.accountsById,
  });

  final List<TagSummary> tags;
  final bool visible;
  final Map<String, Account> accountsById;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final secondary = AppTheme.secondaryText(context);

    return ObsidianCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(LucideIcons.tag, size: 16, color: Color(0xFF8B5CF6)),
              SizedBox(width: 8),
              Text(
                'Pelacak Proyek & #Tag',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (tags.isEmpty)
            Text(
              'Belum ada #hashtag pada periode ini. Tambahkan #liburan, #reimburse, atau #proyek di catatan transaksi / Catat Kilat untuk mengelompokkan biaya acara.',
              style: TextStyle(fontSize: 11.5, color: secondary, height: 1.4),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: tags.map((t) {
                return InkWell(
                  onTap: () => _openTagSheet(context, ref, t),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF8B5CF6).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          t.tag,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF8B5CF6),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          visible
                              ? formatCompactCurrency(t.totalVolume)
                              : '••••',
                          style: AppTheme.moneyStyle(
                            context,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '(${t.txCount})',
                          style: TextStyle(fontSize: 10.5, color: secondary),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  void _openTagSheet(BuildContext context, WidgetRef ref, TagSummary tag) {
    final secondary = AppTheme.secondaryText(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.78),
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard(ctx),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(ctx).padding.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  tag.tag,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF8B5CF6),
                  ),
                ),
                const Spacer(),
                Text(
                  '${tag.txCount} transaksi',
                  style: TextStyle(fontSize: 12, color: secondary),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(LucideIcons.x, size: 19),
                ),
              ],
            ),
            Text(
              'Keluar: ${formatCurrency(tag.totalExpense)}${tag.totalIncome > 0 ? ' • Masuk: ${formatCurrency(tag.totalIncome)}' : ''}',
              style: AppTheme.moneyStyle(
                ctx,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: secondary,
              ),
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: tag.transactions.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, idx) {
                  final tx = tag.transactions[idx];
                  final isInc = tx.type == TransactionTypes.income;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () {
                      Navigator.pop(ctx);
                      showTransactionDetailModal(context, ref, tx);
                    },
                    title: Text(
                      tx.note,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${accountsById[tx.accountId]?.name ?? 'Dompet'} • ${groupedDateLabel(tx.date)}',
                      style: TextStyle(fontSize: 11, color: secondary),
                    ),
                    trailing: Text(
                      '${isInc ? '+' : '-'}${formatCurrency(tx.amount.abs())}',
                      style: AppTheme.moneyStyle(
                        ctx,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isInc ? AppTheme.emerald : AppTheme.rose,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
