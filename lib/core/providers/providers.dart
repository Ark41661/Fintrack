import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';
import 'package:fintrack/core/domain/services/export_import_service.dart';
import 'package:fintrack/core/domain/services/insight_engine.dart';
import 'package:fintrack/core/domain/services/plan_service.dart';
import 'package:fintrack/core/domain/services/security_service.dart';
import 'package:fintrack/core/domain/services/transaction_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final balanceCalculatorProvider = Provider<BalanceCalculator>((ref) {
  return BalanceCalculator(ref.watch(databaseProvider));
});

final transactionServiceProvider = Provider<TransactionService>((ref) {
  return TransactionService(
    ref.watch(databaseProvider),
    ref.watch(balanceCalculatorProvider),
  );
});

final planServiceProvider = Provider<PlanService>((ref) {
  return PlanService(
    ref.watch(databaseProvider),
    ref.watch(balanceCalculatorProvider),
    ref.watch(transactionServiceProvider),
  );
});

final insightEngineProvider = Provider<InsightEngine>((ref) {
  return InsightEngine(
    ref.watch(databaseProvider),
    ref.watch(balanceCalculatorProvider),
  );
});

final exportImportServiceProvider = Provider<ExportImportService>((ref) {
  return ExportImportService(ref.watch(databaseProvider));
});

final securityServiceProvider = Provider<SecurityService>((ref) {
  return SecurityService(ref.watch(databaseProvider));
});

final financialSummaryProvider = FutureProvider<FinancialSummary>((ref) async {
  final calc = ref.watch(balanceCalculatorProvider);
  return calc.getFinancialSummary();
});

final accountsProvider = FutureProvider<List<Account>>((ref) async {
  return ref.watch(databaseProvider).getActiveAccounts();
});

final allAccountsProvider = FutureProvider<List<Account>>((ref) async {
  return ref.watch(databaseProvider).getAllAccounts();
});

final transactionsProvider = FutureProvider<List<Transaction>>((ref) async {
  return ref.watch(databaseProvider).getAllTransactions();
});

final recentTransactionsProvider = FutureProvider<List<Transaction>>((ref) async {
  return ref.watch(databaseProvider).getRecentTransactions();
});

final plansProvider = FutureProvider<List<PlanAllocation>>((ref) async {
  final service = ref.watch(planServiceProvider);
  await service.updateOverdueStatuses();
  return ref.watch(databaseProvider).getAllPlans();
});

final expenseCategoriesProvider = FutureProvider<List<Category>>((ref) async {
  return ref.watch(databaseProvider).getCategoriesByType('expense');
});

final incomeCategoriesProvider = FutureProvider<List<Category>>((ref) async {
  return ref.watch(databaseProvider).getCategoriesByType('income');
});

final insightsProvider = FutureProvider((ref) async {
  return ref.watch(insightEngineProvider).generateInsights();
});

final quickTemplatesProvider = FutureProvider((ref) async {
  return ref.watch(databaseProvider).getQuickTemplates();
});

final recurringProvider = FutureProvider((ref) async {
  return ref.watch(databaseProvider).getActiveRecurring();
});

final budgetsProvider = FutureProvider.family<List<Budget>, DateTime>((ref, month) async {
  return ref.watch(databaseProvider).getBudgetsForMonth(month.month, month.year);
});

final balanceVisibleProvider = StateProvider<bool>((ref) => false); // hide dulu sesuai spec

final profileNameProvider = FutureProvider<String>((ref) async {
  final db = ref.watch(databaseProvider);
  final row = await (db.select(db.appSettings)..where((t) => t.key.equals('profile_name'))).getSingleOrNull();
  final v = row?.value?.trim();
  if (v == null || v.isEmpty) return 'Pengguna';
  return v;
});

void invalidateFinancialData(WidgetRef ref) {
  ref.invalidate(financialSummaryProvider);
  ref.invalidate(accountsProvider);
  ref.invalidate(allAccountsProvider);
  ref.invalidate(transactionsProvider);
  ref.invalidate(recentTransactionsProvider);
  ref.invalidate(plansProvider);
  ref.invalidate(insightsProvider);
  ref.invalidate(recurringProvider);
  ref.invalidate(budgetsProvider(DateTime.now()));
}
