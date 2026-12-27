import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';
import 'package:fintrack/core/domain/services/category_intelligence_service.dart';
import 'package:fintrack/core/domain/services/debt_service.dart';
import 'package:fintrack/core/domain/services/wealth_analytics_service.dart';
import 'package:path_provider/path_provider.dart';

/// Pure-Dart Multi-Sheet Excel (.xlsx / OOXML) Generator — 100% offline & zero xml version clash.
class ExcelExportService {
  ExcelExportService(
    this._db,
    this._calc,
    this._catIntel,
    this._debtService,
  );

  final AppDatabase _db;
  final BalanceCalculator _calc;
  final CategoryIntelligenceService _catIntel;
  final DebtService _debtService;

  Future<Uint8List> buildWorkbookBytes({
    required String periodLabel,
    DateTime? start,
    DateTime? end,
  }) async {
    final summary = await _calc.getFinancialSummary();
    final allTxs = await _db.getAllTransactions();
    final accounts = await _db.getAllAccounts();
    final categories = await _db.getAllCategories();
    final overrides = await _catIntel.getBucketOverrides();
    final debts = await _debtService.getAllDebts();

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

    final rule = _catIntel.calculate503020(
      transactions: periodTxs,
      categories: categories,
      overrides: overrides,
    );
    final savingsRate =
        totalIncome > 0 ? ((totalIncome - totalExpense) / totalIncome * 100) : 0.0;

    // Sheet 1: Ringkasan
    final sheet1Rows = <List<Object>>[
      ['FINTRACK LAPORAN KEUANGAN', periodLabel],
      ['Metrik', 'Nilai'],
      ['Total Kekayaan', summary.totalBalance],
      ['Safe-to-Spend (Bersih)', summary.trueFreeCash],
      ['Dana Terkunci Rencana', summary.allocatedFunds],
      ['Pemasukan Periode', totalIncome],
      ['Pengeluaran Periode', totalExpense],
      ['Arus Kas Bersih', totalIncome - totalExpense],
      ['Savings Rate (%)', double.parse(savingsRate.toStringAsFixed(1))],
      ['Kebutuhan 50% (Rp)', rule.needsAmount],
      ['Keinginan 30% (Rp)', rule.wantsAmount],
      ['Tabungan 20% (Rp)', rule.savingsAmount],
    ];

    // Sheet 2: Mutasi
    final sheet2Rows = <List<Object>>[
      ['Tanggal', 'Tipe', 'Dompet', 'Kategori', 'Tag', 'Catatan', 'Nominal', 'Biaya Admin'],
      ...periodTxs.map((tx) {
        final d =
            '${tx.date.year}-${tx.date.month.toString().padLeft(2, '0')}-${tx.date.day.toString().padLeft(2, '0')}';
        final tags = WealthAnalyticsService.extractTags(tx.note).join(' ');
        return <Object>[
          d,
          TransactionTypes.label(tx.type),
          accountsById[tx.accountId]?.name ?? tx.accountId,
          categoriesById[tx.categoryId]?.name ?? '-',
          tags,
          tx.note,
          tx.amount,
          tx.feeAmount,
        ];
      }),
    ];

    // Sheet 3: Per Kategori
    final sortedCats = expenseByCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sheet3Rows = <List<Object>>[
      ['Kategori', 'Kelompok 50/30/20', 'Total Pengeluaran', 'Porsi (%)'],
      ...sortedCats.map((e) {
        final cat = categoriesById[e.key];
        final bucket = _catIntel.resolveBucket(cat, overrides);
        final pct = totalExpense > 0 ? (e.value / totalExpense * 100) : 0.0;
        return <Object>[
          cat?.name ?? 'Lain-lain',
          bucket.shortLabel,
          e.value,
          double.parse(pct.toStringAsFixed(1)),
        ];
      }),
    ];

    // Sheet 4: Hutang & Piutang
    final sheet4Rows = <List<Object>>[
      ['Nama Pihak', 'Tipe', 'Dompet', 'Total', 'Terbayar', 'Sisa', 'Status', 'Jatuh Tempo', 'Catatan'],
      ...debts.map((d) => <Object>[
            d.personName,
            DebtTypes.label(d.type),
            d.accountName ?? '-',
            d.totalAmount,
            d.paidAmount,
            d.remainingAmount,
            d.isSettled ? 'Lunas' : 'Aktif',
            d.dueDate != null
                ? '${d.dueDate!.year}-${d.dueDate!.month.toString().padLeft(2, '0')}-${d.dueDate!.day.toString().padLeft(2, '0')}'
                : '-',
            d.note,
          ]),
    ];

    final sheets = <(String name, List<List<Object>> rows)>[
      ('Ringkasan', sheet1Rows),
      ('Mutasi', sheet2Rows),
      ('Per Kategori', sheet3Rows),
      ('Hutang Piutang', sheet4Rows),
    ];

    return _encodeOoxmlWorkbook(sheets);
  }

  Future<String> exportWorkbookFile({
    required String periodLabel,
    required String fileSuffix,
    DateTime? start,
    DateTime? end,
  }) async {
    final bytes = await buildWorkbookBytes(
      periodLabel: periodLabel,
      start: start,
      end: end,
    );
    final dir = await getApplicationDocumentsDirectory();
    final safe = fileSuffix.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final file = File('${dir.path}/FinTrack_Laporan_$safe.xlsx');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Uint8List _encodeOoxmlWorkbook(List<(String name, List<List<Object>> rows)> sheets) {
    final archive = Archive();

    void addXml(String path, String content) {
      final bytes = utf8.encode(content);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    // 1. [Content_Types].xml
    final sheetOverrides = List.generate(
      sheets.length,
      (i) =>
          '<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
    ).join();
    addXml(
      '[Content_Types].xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
          '$sheetOverrides'
          '</Types>',
    );

    // 2. _rels/.rels
    addXml(
      '_rels/.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
          '</Relationships>',
    );

    // 3. xl/workbook.xml
    final sheetDefs = List.generate(
      sheets.length,
      (i) =>
          '<sheet name="${_xmlEscape(sheets[i].$1)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>',
    ).join();
    addXml(
      'xl/workbook.xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets>$sheetDefs</sheets>'
          '</workbook>',
    );

    // 4. xl/_rels/workbook.xml.rels
    final sheetRels = List.generate(
      sheets.length,
      (i) =>
          '<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>',
    ).join();
    addXml(
      'xl/_rels/workbook.xml.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '$sheetRels'
          '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
          '</Relationships>',
    );

    // 5. xl/styles.xml (style 0 = normal, style 1 = Obsidian header white bold, style 2 = currency number)
    addXml(
      'xl/styles.xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<fonts count="2">'
          '<font><sz val="11"/><name val="Calibri"/></font>'
          '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
          '</fonts>'
          '<fills count="3">'
          '<fill><patternFill patternType="none"/></fill>'
          '<fill><patternFill patternType="gray125"/></fill>'
          '<fill><patternFill patternType="solid"><fgColor rgb="FF0F172A"/><bgColor indexed="64"/></patternFill></fill>'
          '</fills>'
          '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
          '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
          '<cellXfs count="3">'
          '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
          '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
          '<xf numFmtId="3" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
          '</cellXfs>'
          '</styleSheet>',
    );

    // 6. xl/worksheets/sheetN.xml
    for (var s = 0; s < sheets.length; s++) {
      final rows = sheets[s].$2;
      final buf = StringBuffer()
        ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
        ..write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">')
        ..write('<sheetData>');

      for (var r = 0; r < rows.length; r++) {
        final rowIndex = r + 1;
        final isHeader = r == 0;
        buf.write('<row r="$rowIndex">');
        for (var c = 0; c < rows[r].length; c++) {
          final ref = '${_colLetter(c)}$rowIndex';
          final val = rows[r][c];
          if (val is num) {
            final styleAttr = isHeader ? ' s="1"' : ' s="2"';
            buf.write('<c r="$ref"$styleAttr><v>$val</v></c>');
          } else {
            final styleAttr = isHeader ? ' s="1"' : '';
            buf.write(
              '<c r="$ref" t="inlineStr"$styleAttr><is><t>${_xmlEscape(val.toString())}</t></is></c>',
            );
          }
        }
        buf.write('</row>');
      }
      buf.write('</sheetData></worksheet>');
      addXml('xl/worksheets/sheet${s + 1}.xml', buf.toString());
    }

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  static String _colLetter(int index) {
    var n = index;
    var out = '';
    while (n >= 0) {
      out = String.fromCharCode(65 + (n % 26)) + out;
      n = (n ~/ 26) - 1;
    }
    return out;
  }

  static String _xmlEscape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
