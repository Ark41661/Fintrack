import 'package:drift/drift.dart';
import 'package:fintrack/core/database/connection/connection.dart';
import 'package:fintrack/core/database/seed_data.dart';
import 'package:fintrack/core/database/tables/accounts.dart';
import 'package:fintrack/core/database/tables/categories.dart';
import 'package:fintrack/core/database/tables/extras.dart';
import 'package:fintrack/core/database/tables/plans.dart';
import 'package:fintrack/core/database/tables/transactions.dart';
import 'package:uuid/uuid.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  Accounts,
  Categories,
  Transactions,
  PlanAllocations,
  PlanAllocationSources,
  Budgets,
  QuickTemplates,
  RecurringTransactions,
  AppSettings,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _seedCategories();
        },
        onUpgrade: (m, from, to) async {
          if (from < 3) {
            // Bersihkan SEMUA demo agar kosong kecuali kategori
            await customStatement('DELETE FROM accounts');
            await customStatement('DELETE FROM recurring_transactions');
            await customStatement('DELETE FROM budgets');
            await customStatement('DELETE FROM plan_allocations');
            await customStatement('DELETE FROM plan_allocation_sources');
            await customStatement('DELETE FROM transactions');
            await customStatement('DELETE FROM quick_templates');
            await customStatement('DELETE FROM app_settings WHERE key = \'profile_name\'');
            // pastikan kategori ada
            final cats = await customSelect('SELECT COUNT(*) as c FROM categories').getSingleOrNull();
            final count = cats?.data['c'] as int? ?? 0;
            if (count == 0) await _seedCategories();
          }
        },
      );

  Future<void> _seedCategories() async {
    const uuid = Uuid();
    for (final cat in DefaultCategories.all()) {
      await into(categories).insert(CategoriesCompanion.insert(
        id: uuid.v4(),
        name: cat['name'] as String,
        type: cat['type'] as String,
        icon: Value(cat['icon'] as String),
        color: Value(cat['color'] as int),
        isDefault: Value(cat['isDefault'] as bool),
      ));
    }
  }

  // Data awal kosong - hanya kategori default, rekening/tagihan/budget tidak di-seed
  Future<void> ensureDemoData() async {
    final cats = await select(categories).get();
    if (cats.isEmpty) await _seedCategories();
  }

  // --- Accounts ---

  Future<List<Account>> getActiveAccounts() =>
      (select(accounts)..where((a) => a.isActive.equals(true))).get();

  Future<List<Account>> getAllAccounts() => select(accounts).get();

  Future<Account?> getAccountById(String id) =>
      (select(accounts)..where((a) => a.id.equals(id))).getSingleOrNull();

  Future<int> insertAccount(AccountsCompanion account) =>
      into(accounts).insert(account);

  Future<bool> updateAccount(AccountsCompanion account) =>
      update(accounts).replace(account);

  Future<int> archiveAccount(String id) => (update(accounts)
        ..where((a) => a.id.equals(id)))
      .write(const AccountsCompanion(isActive: Value(false)));

  // --- Categories ---

  Future<List<Category>> getCategoriesByType(String type) => (select(categories)
        ..where((c) => c.type.equals(type) & c.isArchived.equals(false))
        ..orderBy([(c) => OrderingTerm.asc(c.name)]))
      .get();

  Future<Category?> getCategoryByName(String name) => (select(categories)
        ..where((c) => c.name.equals(name)))
      .getSingleOrNull();

  Future<Category?> getCategoryById(String id) =>
      (select(categories)..where((c) => c.id.equals(id))).getSingleOrNull();

  // --- Transactions ---

  Future<List<Transaction>> getAllTransactions() => (select(transactions)
        ..orderBy([(t) => OrderingTerm.desc(t.date)]))
      .get();

  Future<List<Transaction>> getTransactionsForAccount(String accountId) =>
      (select(transactions)
            ..where((t) =>
                t.accountId.equals(accountId) |
                t.toAccountId.equals(accountId))
            ..orderBy([(t) => OrderingTerm.desc(t.date)]))
          .get();

  Future<List<Transaction>> getRecentTransactions({int limit = 5}) =>
      (select(transactions)
            ..orderBy([(t) => OrderingTerm.desc(t.date)])
            ..limit(limit))
          .get();

  Future<List<Transaction>> getTransactionsInRange(
    DateTime start,
    DateTime end,
  ) =>
      (select(transactions)
            ..where((t) => t.date.isBiggerOrEqualValue(start) &
                t.date.isSmallerThanValue(end))
            ..orderBy([(t) => OrderingTerm.desc(t.date)]))
          .get();

  Future<int> insertTransaction(TransactionsCompanion tx) =>
      into(transactions).insert(tx);

  Future<bool> deleteTransaction(String id) =>
      (delete(transactions)..where((t) => t.id.equals(id))).go().then((c) => c > 0);

  // --- Plans ---

  Future<List<PlanAllocation>> getAllPlans() => (select(planAllocations)
        ..orderBy([(p) => OrderingTerm.asc(p.deadline)]))
      .get();

  Future<List<PlanAllocation>> getActivePlans() => (select(planAllocations)
        ..where((p) =>
            p.status.equals('active') | p.status.equals('funded') | p.status.equals('overdue')))
      .get();

  Future<PlanAllocation?> getPlanById(String id) => (select(planAllocations)
        ..where((p) => p.id.equals(id)))
      .getSingleOrNull();

  Future<int> insertPlan(PlanAllocationsCompanion plan) =>
      into(planAllocations).insert(plan);

  Future<bool> updatePlan(PlanAllocation plan) =>
      update(planAllocations).replace(plan);

  Future<int> insertPlanSource(PlanAllocationSourcesCompanion source) =>
      into(planAllocationSources).insert(source);

  Future<List<PlanAllocationSource>> getPlanSources(String planId) =>
      (select(planAllocationSources)..where((s) => s.planId.equals(planId))).get();

  Future<List<PlanAllocationSource>> getAllPlanSources() => select(planAllocationSources).get();

  // --- Budgets ---

  Future<List<Budget>> getBudgetsForMonth(int month, int year) =>
      (select(budgets)
            ..where((b) => b.month.equals(month) & b.year.equals(year)))
          .get();

  Future<int> upsertBudget(BudgetsCompanion budget) =>
      into(budgets).insertOnConflictUpdate(budget);

  Future<bool> deleteBudget(String id) =>
      (delete(budgets)..where((b) => b.id.equals(id))).go().then((c) => c > 0);

  // --- Quick Templates ---

  Future<List<QuickTemplate>> getQuickTemplates() => (select(quickTemplates)
        ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
      .get();

  Future<int> insertTemplate(QuickTemplatesCompanion template) =>
      into(quickTemplates).insert(template);

  Future<bool> deleteTemplate(String id) =>
      (delete(quickTemplates)..where((t) => t.id.equals(id))).go().then((c) => c > 0);

  // --- Recurring ---

  Future<List<RecurringTransaction>> getActiveRecurring() =>
      (select(recurringTransactions)..where((r) => r.isActive.equals(true))).get();

  Future<List<RecurringTransaction>> getAllRecurring() => select(recurringTransactions).get();

  Future<RecurringTransaction?> getRecurringById(String id) =>
      (select(recurringTransactions)..where((r) => r.id.equals(id))).getSingleOrNull();

  Future<int> insertRecurring(RecurringTransactionsCompanion r) =>
      into(recurringTransactions).insert(r);

  Future<bool> updateRecurring(RecurringTransaction r) =>
      update(recurringTransactions).replace(r);

  Future<bool> deleteRecurring(String id) =>
      (delete(recurringTransactions)..where((r) => r.id.equals(id))).go().then((c) => c > 0);

  // --- Settings ---

  Future<String?> getSetting(String key) async {
    final row = await (select(appSettings)..where((s) => s.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> setSetting(String key, String value) =>
      into(appSettings).insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: key, value: value),
      );

  // --- Export helpers ---

  Future<List<Category>> getAllCategories() => select(categories).get();
}

LazyDatabase _openConnection() => openConnection();
