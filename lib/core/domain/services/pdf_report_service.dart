import 'dart:io';

import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';
import 'package:fintrack/core/domain/services/category_intelligence_service.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class PdfReportService {
  PdfReportService(this._db, this._calc, this._catIntel);

  final AppDatabase _db;
  final BalanceCalculator _calc;
  final CategoryIntelligenceService _catIntel;

  static const _obsidian = PdfColor.fromInt(0xFF0F172A);
  static const _emerald = PdfColor.fromInt(0xFF059669);
  static const _rose = PdfColor.fromInt(0xFFE11D48);
  static const _amber = PdfColor.fromInt(0xFFD97706);
  static const _sky = PdfColor.fromInt(0xFF0284C7);
  static const _slate = PdfColor.fromInt(0xFF64748B);
  static const _lightBg = PdfColor.fromInt(0xFFF8FAFC);
  static const _border = PdfColor.fromInt(0xFFE2E8F0);

  Future<pw.ThemeData> _loadTheme() async {
    try {
      final regData = await rootBundle.load('assets/fonts/PlusJakartaSans-Regular.ttf');
      final boldData = await rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf');
      return pw.ThemeData.withFont(
        base: pw.Font.ttf(regData),
        bold: pw.Font.ttf(boldData),
      );
    } catch (_) {
      return pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
      );
    }
  }

  Future<Uint8List> buildStatementBytes({
    required String periodLabel,
    DateTime? start,
    DateTime? end,
  }) async {
    final theme = await _loadTheme();
    final summary = await _calc.getFinancialSummary();
    final allTxs = await _db.getAllTransactions();
    final accounts = await _db.getAllAccounts();
    final categories = await _db.getAllCategories();
    final overrides = await _catIntel.getBucketOverrides();
    final profileName = (await _db.getSetting('profile_name'))?.trim();

    final periodTxs = (start != null && end != null)
        ? allTxs
            .where((t) => !t.date.isBefore(start) && t.date.isBefore(end))
            .toList()
        : allTxs;

    final accountsById = {for (final a in accounts) a.id: a};
    final categoriesById = {for (final c in categories) c.id: c};

    double totalIncome = 0;
    double totalExpense = 0;
    final expenseByCat = <String, double>{};

    for (final tx in periodTxs) {
      if (tx.type == TransactionTypes.income ||
          (tx.type == TransactionTypes.adjustment && tx.amount > 0)) {
        totalIncome += tx.amount;
      } else if (tx.type == TransactionTypes.expense) {
        totalExpense += tx.amount;
        final k = tx.categoryId ?? '_none';
        expenseByCat[k] = (expenseByCat[k] ?? 0) + tx.amount;
      } else if (tx.type == TransactionTypes.transfer && tx.feeAmount > 0) {
        totalExpense += tx.feeAmount;
      } else if (tx.type == TransactionTypes.adjustment && tx.amount < 0) {
        totalExpense += tx.amount.abs();
      }
    }

    final netFlow = totalIncome - totalExpense;
    final savingsRate = totalIncome > 0 ? (netFlow / totalIncome * 100) : 0.0;
    final rule = _catIntel.calculate503020(
      transactions: periodTxs,
      categories: categories,
      overrides: overrides,
    );

    final topCats = expenseByCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final now = DateTime.now();
    final generatedStr =
        '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';

    final doc = pw.Document(
      theme: theme,
      title: 'FinTrack e-Statement $periodLabel',
      author: 'FinTrack Obsidian Wealth',
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: _border)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'FinTrack Offline Wealth Statement | Dicetak $generatedStr',
                style: const pw.TextStyle(fontSize: 8, color: _slate),
              ),
              pw.Text(
                'Halaman ${context.pageNumber} / ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: _slate),
              ),
            ],
          ),
        ),
        build: (context) => [
          // Obsidian Header Banner
          pw.Container(
            padding: const pw.EdgeInsets.all(18),
            decoration: pw.BoxDecoration(
              color: _obsidian,
              borderRadius: pw.BorderRadius.circular(12),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Row(
                      children: [
                        pw.Container(
                          width: 24,
                          height: 24,
                          alignment: pw.Alignment.center,
                          decoration: pw.BoxDecoration(
                            color: _emerald,
                            borderRadius: pw.BorderRadius.circular(6),
                          ),
                          child: pw.Text(
                            'F',
                            style: pw.TextStyle(
                              color: PdfColors.white,
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        pw.SizedBox(width: 8),
                        pw.Text(
                          'FINTRACK',
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 16,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      'Laporan Keuangan Bulanan (e-Statement)',
                      style: const pw.TextStyle(
                        color: PdfColor.fromInt(0xFF94A3B8),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      periodLabel,
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      'Pemilik: ${(profileName != null && profileName.isNotEmpty) ? profileName : 'Pengguna'}',
                      style: const pw.TextStyle(
                        color: PdfColor.fromInt(0xFFCBD5E1),
                        fontSize: 9,
                      ),
                    ),
                    pw.Text(
                      'Safe-to-Spend: ${formatCurrency(summary.trueFreeCash)}',
                      style: pw.TextStyle(
                        color: const PdfColor.fromInt(0xFF34D399),
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // KPI Grid
          pw.Row(
            children: [
              _kpiBox('Total Kekayaan', formatCurrency(summary.totalBalance), _obsidian),
              pw.SizedBox(width: 8),
              _kpiBox('Pemasukan', formatCurrency(totalIncome), _emerald),
              pw.SizedBox(width: 8),
              _kpiBox('Pengeluaran', formatCurrency(totalExpense), _rose),
              pw.SizedBox(width: 8),
              _kpiBox(
                'Arus Bersih',
                '${netFlow >= 0 ? '+' : ''}${formatCompactCurrency(netFlow)} (${savingsRate.toStringAsFixed(0)}%)',
                netFlow >= 0 ? _emerald : _rose,
              ),
            ],
          ),
          pw.SizedBox(height: 16),

          // 50/30/20 Section
          pw.Text(
            'Evaluasi Rasio 50 / 30 / 20',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _obsidian),
          ),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: _lightBg,
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: _border),
            ),
            child: pw.Row(
              children: [
                _bucketMetric(
                  'Kebutuhan (Ideal 50%)',
                  formatCurrency(rule.needsAmount),
                  '${rule.needsPct.toStringAsFixed(0)}%',
                  _sky,
                ),
                _bucketMetric(
                  'Keinginan (Ideal 30%)',
                  formatCurrency(rule.wantsAmount),
                  '${rule.wantsPct.toStringAsFixed(0)}%',
                  _amber,
                ),
                _bucketMetric(
                  'Tabungan (Ideal 20%)',
                  formatCurrency(rule.savingsAmount),
                  '${rule.savingsPct.toStringAsFixed(0)}%',
                  _emerald,
                ),
              ],
            ),
          ),

          if (topCats.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text(
              'Top Kategori Pengeluaran',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _obsidian),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 9,
                color: PdfColors.white,
              ),
              headerDecoration: const pw.BoxDecoration(color: _obsidian),
              cellStyle: const pw.TextStyle(fontSize: 9),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              border: pw.TableBorder.all(color: _border, width: 0.5),
              headers: ['Kategori', 'Kelompok', 'Nominal', 'Porsi'],
              data: topCats.take(8).map((e) {
                final cat = categoriesById[e.key];
                final bucket = _catIntel.resolveBucket(cat, overrides);
                final pct = totalExpense > 0 ? (e.value / totalExpense * 100) : 0.0;
                return [
                  cat?.name ?? 'Lain-lain',
                  bucket.shortLabel,
                  formatCurrency(e.value),
                  '${pct.toStringAsFixed(1)}%',
                ];
              }).toList(),
            ),
          ],

          pw.SizedBox(height: 16),
          pw.Text(
            'Rincian Mutasi Transaksi (${periodTxs.length})',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _obsidian),
          ),
          pw.SizedBox(height: 6),
          if (periodTxs.isEmpty)
            pw.Text(
              'Tidak ada transaksi pada periode ini.',
              style: const pw.TextStyle(fontSize: 10, color: _slate),
            )
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 8.5,
                color: PdfColors.white,
              ),
              headerDecoration: const pw.BoxDecoration(color: _obsidian),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              border: pw.TableBorder.all(color: _border, width: 0.5),
              columnWidths: {
                0: const pw.FixedColumnWidth(58),
                1: const pw.FlexColumnWidth(2.4),
                2: const pw.FlexColumnWidth(1.3),
                3: const pw.FlexColumnWidth(1.3),
                4: const pw.FlexColumnWidth(1.5),
              },
              headers: ['Tanggal', 'Keterangan', 'Dompet', 'Kategori', 'Nominal'],
              data: periodTxs.map((tx) {
                final dStr =
                    '${tx.date.day.toString().padLeft(2, '0')}/${tx.date.month.toString().padLeft(2, '0')}/${tx.date.year}';
                final accName = accountsById[tx.accountId]?.name ?? '-';
                final catName = categoriesById[tx.categoryId]?.name ??
                    TransactionTypes.label(tx.type);
                final desc = tx.note.isNotEmpty ? tx.note : catName;
                final isInc = tx.type == TransactionTypes.income ||
                    (tx.type == TransactionTypes.adjustment && tx.amount > 0);
                final sign = tx.type == TransactionTypes.transfer
                    ? ''
                    : (isInc ? '+' : '-');
                return [
                  dStr,
                  desc,
                  accName,
                  catName,
                  '$sign${formatCurrency(tx.amount.abs())}',
                ];
              }).toList(),
            ),
        ],
      ),
    );

    return doc.save();
  }

  Future<String> exportMonthlyStatementPdf({
    required String periodLabel,
    required String fileSuffix,
    DateTime? start,
    DateTime? end,
  }) async {
    final bytes = await buildStatementBytes(
      periodLabel: periodLabel,
      start: start,
      end: end,
    );
    final dir = await getApplicationDocumentsDirectory();
    final safeSuffix = fileSuffix.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final file = File('${dir.path}/FinTrack_Statement_$safeSuffix.pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  pw.Widget _kpiBox(String label, String value, PdfColor valueColor) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          color: _lightBg,
          borderRadius: pw.BorderRadius.circular(8),
          border: pw.Border.all(color: _border),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: _slate)),
            pw.SizedBox(height: 4),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: valueColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  pw.Widget _bucketMetric(String label, String amount, String pct, PdfColor color) {
    return pw.Expanded(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: _slate)),
          pw.SizedBox(height: 3),
          pw.Row(
            children: [
              pw.Text(
                pct,
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  color: color,
                ),
              ),
              pw.SizedBox(width: 6),
              pw.Text(
                amount,
                style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
