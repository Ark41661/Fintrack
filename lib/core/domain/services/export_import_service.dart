import 'dart:convert';
import 'dart:io';

import 'package:fintrack/core/database/app_database.dart';
import 'package:path_provider/path_provider.dart';

class ExportImportService {
  ExportImportService(this._db);

  final AppDatabase _db;
  static const schemaVersion = 1;

  Future<Map<String, dynamic>> exportToJson() async {
    final accounts = await _db.getAllAccounts();
    final categories = await _db.getAllCategories();
    final transactions = await _db.getAllTransactions();
    final plans = await _db.getAllPlans();
    final budgets = await _db.select(_db.budgets).get();
    final templates = await _db.getQuickTemplates();
    final recurring = await _db.getActiveRecurring();
    final planSources = <Map<String, dynamic>>[];
    for (final plan in plans) {
      final sources = await _db.getPlanSources(plan.id);
      for (final s in sources) {
        planSources.add(s.toJson());
      }
    }

    return {
      'schemaVersion': schemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'accounts': accounts.map((a) => a.toJson()).toList(),
      'categories': categories.map((c) => c.toJson()).toList(),
      'transactions': transactions.map((t) => t.toJson()).toList(),
      'planAllocations': plans.map((p) => p.toJson()).toList(),
      'planAllocationSources': planSources,
      'budgets': budgets.map((b) => b.toJson()).toList(),
      'quickTemplates': templates.map((t) => t.toJson()).toList(),
      'recurringTransactions': recurring.map((r) => r.toJson()).toList(),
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
      await exportToFile();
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
    });
  }

  Future<void> importFromFile(String path) async {
    final content = await File(path).readAsString();
    final data = jsonDecode(content) as Map<String, dynamic>;
    await importFromJson(data);
  }

  void _validateSchema(Map<String, dynamic> data) {
    final version = data['schemaVersion'];
    if (version == null || version is! int) {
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

  Future<String> exportTransactionsCsv() async {
    final txs = await _db.getAllTransactions();
    final categories = {for (final c in await _db.getAllCategories()) c.id: c.name};
    final accounts = {for (final a in await _db.getAllAccounts()) a.id: a.name};

    final buffer = StringBuffer('id,type,amount,account,to_account,category,plan_id,fee,date,note\n');
    for (final tx in txs) {
      buffer.writeln([
        tx.id,
        tx.type,
        tx.amount,
        accounts[tx.accountId] ?? tx.accountId,
        tx.toAccountId != null ? accounts[tx.toAccountId] ?? tx.toAccountId : '',
        tx.categoryId != null ? categories[tx.categoryId] ?? tx.categoryId : '',
        tx.planId ?? '',
        tx.feeAmount,
        tx.date.toIso8601String(),
        '"${tx.note.replaceAll('"', '""')}"',
      ].join(','));
    }

    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/fintrack_transactions.csv';
    await File(path).writeAsString(buffer.toString());
    return path;
  }

  Future<String> exportAccountsCsv() async {
    final accounts = await _db.getAllAccounts();
    final buffer = StringBuffer('id,name,type,initial_balance,is_active,created_at\n');
    for (final a in accounts) {
      buffer.writeln(
          '${a.id},${a.name},${a.type},${a.initialBalance},${a.isActive},${a.createdAt.toIso8601String()}');
    }
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/fintrack_accounts.csv';
    await File(path).writeAsString(buffer.toString());
    return path;
  }
}
