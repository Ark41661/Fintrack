import 'dart:convert';
import 'dart:io';

import 'package:fintrack/core/database/app_database.dart';
import 'package:path_provider/path_provider.dart';

class ExportImportService {
  ExportImportService(this._db);

  final AppDatabase _db;
  static const schemaVersion = 2;

  String _csvEscape(String value) {
    final escaped = value.replaceAll('"', '""');
    if (escaped.contains(',') || escaped.contains('"') || escaped.contains('\n')) {
      return '"$escaped"';
    }
    return escaped;
  }

  Future<Map<String, dynamic>> exportToJson() async {
    final accounts = await _db.getAllAccounts();
    final categories = await _db.getAllCategories();
    final transactions = await _db.getAllTransactions();
    final plans = await _db.getAllPlans();
    final planSources = await _db.getAllPlanSources();
    final budgets = await _db.select(_db.budgets).get();
    final templates = await _db.getQuickTemplates();
    final recurring = await _db.getAllRecurring();
    final settings = await _db.getAllSettings();

    return {
      'schemaVersion': schemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'accounts': accounts.map((a) => a.toJson()).toList(),
      'categories': categories.map((c) => c.toJson()).toList(),
      'transactions': transactions.map((t) => t.toJson()).toList(),
      'planAllocations': plans.map((p) => p.toJson()).toList(),
      'planAllocationSources': planSources.map((s) => s.toJson()).toList(),
      'budgets': budgets.map((b) => b.toJson()).toList(),
      'quickTemplates': templates.map((t) => t.toJson()).toList(),
      'recurringTransactions': recurring.map((r) => r.toJson()).toList(),
      'appSettings': settings
          .where((s) => s.key != 'pin_set')
          .map((s) => s.toJson())
          .toList(),
    };
  }

  Future<String> exportToFile() async {
    final data = await exportToJson();
    final dir = await getApplicationDocumentsDirectory();
    final path =
        '${dir.path}/fintrack_backup_${DateTime.now().millisecondsSinceEpoch}.json';
    final file = File(path);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(data),
    );
    return path;
  }

  Future<void> importFromJson(Map<String, dynamic> data, {bool backup = true}) async {
    _validateSchema(data);

    if (backup) {
      try {
        await exportToFile();
      } catch (_) {
        // Jangan gagalkan import hanya karena auto-backup lokal gagal.
      }
    }

    await _db.transaction(() async {
      await _db.delete(_db.planAllocationSources).go();
      await _db.delete(_db.transactions).go();
      await _db.delete(_db.planAllocations).go();
      await _db.delete(_db.budgets).go();
      await _db.delete(_db.quickTemplates).go();
      await _db.delete(_db.recurringTransactions).go();
      await _db.delete(_db.categories).go();
      await _db.delete(_db.accounts).go();

      for (final raw in data['accounts'] as List) {
        await _db.into(_db.accounts).insert(
              Account.fromJson(raw as Map<String, dynamic>),
            );
      }
      for (final raw in data['categories'] as List) {
        await _db.into(_db.categories).insert(
              Category.fromJson(raw as Map<String, dynamic>),
            );
      }
      for (final raw in data['planAllocations'] as List) {
        await _db.into(_db.planAllocations).insert(
              PlanAllocation.fromJson(raw as Map<String, dynamic>),
            );
      }
      for (final raw in (data['planAllocationSources'] as List? ?? [])) {
        await _db.into(_db.planAllocationSources).insert(
              PlanAllocationSource.fromJson(raw as Map<String, dynamic>),
            );
      }
      for (final raw in data['transactions'] as List) {
        await _db.into(_db.transactions).insert(
              Transaction.fromJson(raw as Map<String, dynamic>),
            );
      }
      for (final raw in (data['budgets'] as List? ?? [])) {
        await _db.into(_db.budgets).insert(
              Budget.fromJson(raw as Map<String, dynamic>),
            );
      }
      for (final raw in (data['quickTemplates'] as List? ?? [])) {
        await _db.into(_db.quickTemplates).insert(
              QuickTemplate.fromJson(raw as Map<String, dynamic>),
            );
      }
      for (final raw in (data['recurringTransactions'] as List? ?? [])) {
        await _db.into(_db.recurringTransactions).insert(
              RecurringTransaction.fromJson(raw as Map<String, dynamic>),
            );
      }
      for (final raw in (data['appSettings'] as List? ?? [])) {
        final setting = AppSetting.fromJson(raw as Map<String, dynamic>);
        if (setting.key != 'pin_set') {
          await _db.setSetting(setting.key, setting.value);
        }
      }
    });
  }

  Future<void> importFromFile(String path) async {
    final content = await File(path).readAsString();
    final data = jsonDecode(content) as Map<String, dynamic>;
    await importFromJson(data);
  }

  void _validateSchema(Map<String, dynamic> data) {
    final version = data['schemaVersion'];
    if (version == null || version is! int || version < 1) {
      throw Exception('File backup tidak valid: schemaVersion hilang');
    }
    if (version > schemaVersion) {
      throw Exception('Versi backup lebih baru dari aplikasi');
    }
    for (final key in ['accounts', 'categories', 'transactions', 'planAllocations']) {
      if (data[key] == null || data[key] is! List) {
        throw Exception('File backup tidak valid: $key hilang');
      }
    }
  }

  Future<String> exportTransactionsCsv({
    DateTime? start,
    DateTime? end,
    String fileSuffix = 'all',
  }) async {
    final txs = (start != null && end != null)
        ? await _db.getTransactionsInRange(start, end)
        : await _db.getAllTransactions();
    final categories = {for (final c in await _db.getAllCategories()) c.id: c.name};
    final accounts = {for (final a in await _db.getAllAccounts()) a.id: a.name};

    final buffer = StringBuffer(
      'id,type,amount,account,to_account,category,plan_id,fee,date,note\n',
    );
    for (final tx in txs) {
      buffer.writeln([
        _csvEscape(tx.id),
        _csvEscape(tx.type),
        tx.amount.toStringAsFixed(0),
        _csvEscape(accounts[tx.accountId] ?? tx.accountId),
        _csvEscape(tx.toAccountId != null
            ? accounts[tx.toAccountId] ?? tx.toAccountId!
            : ''),
        _csvEscape(tx.categoryId != null
            ? categories[tx.categoryId] ?? tx.categoryId!
            : ''),
        _csvEscape(tx.planId ?? ''),
        tx.feeAmount.toStringAsFixed(0),
        _csvEscape(tx.date.toIso8601String()),
        _csvEscape(tx.note),
      ].join(','));
    }

    final dir = await getApplicationDocumentsDirectory();
    final safeSuffix = fileSuffix.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final path = '${dir.path}/fintrack_transactions_$safeSuffix.csv';
    await File(path).writeAsString(buffer.toString());
    return path;
  }

  Future<String> exportAccountsCsv() async {
    final accounts = await _db.getAllAccounts();
    final buffer = StringBuffer('id,name,type,initial_balance,is_active,created_at\n');
    for (final a in accounts) {
      buffer.writeln([
        _csvEscape(a.id),
        _csvEscape(a.name),
        _csvEscape(a.type),
        a.initialBalance.toStringAsFixed(0),
        a.isActive,
        _csvEscape(a.createdAt.toIso8601String()),
      ].join(','));
    }
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/fintrack_accounts.csv';
    await File(path).writeAsString(buffer.toString());
    return path;
  }
}
