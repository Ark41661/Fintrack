import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/services/auto_backup_service.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';
import 'package:fintrack/core/domain/services/category_intelligence_service.dart';
import 'package:fintrack/core/domain/services/debt_service.dart';
import 'package:fintrack/core/domain/services/excel_export_service.dart';
import 'package:fintrack/core/domain/services/export_import_service.dart';
import 'package:fintrack/core/domain/services/habit_service.dart';
import 'package:fintrack/core/domain/services/insight_engine.dart';
import 'package:fintrack/core/domain/services/native_bridge_service.dart';
import 'package:fintrack/core/domain/services/notification_service.dart';
import 'package:fintrack/core/domain/services/pdf_report_service.dart';
import 'package:fintrack/core/domain/services/plan_service.dart';
import 'package:fintrack/core/domain/services/security_service.dart';
import 'package:fintrack/core/domain/services/smart_input_parser.dart';
import 'package:fintrack/core/domain/services/transaction_service.dart';
import 'package:fintrack/core/domain/services/update_check_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef BudgetPeriod = ({int year, int month});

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

final categoryIntelligenceServiceProvider = Provider<CategoryIntelligenceService>((ref) {
  return CategoryIntelligenceService(ref.watch(databaseProvider));
});

final category503020TagsProvider = FutureProvider<Map<String, BudgetBucket>>((ref) async {
  return ref.watch(categoryIntelligenceServiceProvider).getBucketOverrides();
});

final categoryKeywordRulesProvider = FutureProvider<Map<String, String>>((ref) async {
  return ref.watch(categoryIntelligenceServiceProvider).getCustomKeywordRules();
});

final smartInputParserProvider = Provider<SmartInputParser>((ref) {
  return SmartInputParser(ref.watch(categoryIntelligenceServiceProvider));
});

final debtServiceProvider = Provider<DebtService>((ref) {
  return DebtService(
    ref.watch(databaseProvider),
    ref.watch(transactionServiceProvider),
  );
});

final debtsProvider = FutureProvider<List<DebtRecord>>((ref) async {
  return ref.watch(debtServiceProvider).getAllDebts();
});

final debtSummaryProvider = FutureProvider<DebtSummary>((ref) async {
  return ref.watch(debtServiceProvider).getSummary();
});

final pdfReportServiceProvider = Provider<PdfReportService>((ref) {
  return PdfReportService(
    ref.watch(databaseProvider),
    ref.watch(balanceCalculatorProvider),
    ref.watch(categoryIntelligenceServiceProvider),
  );
});

final habitServiceProvider = Provider<HabitService>((ref) {
  return HabitService(ref.watch(databaseProvider));
});

final userProfileProvider = FutureProvider<UserProfileData>((ref) async {
  return ref.watch(habitServiceProvider).getUserProfile();
});

final habitStatusProvider = FutureProvider<HabitStatus>((ref) async {
  return ref.watch(habitServiceProvider).getHabitStatus();
});

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService(
    ref.watch(databaseProvider),
    ref.watch(debtServiceProvider),
  );
});

final notificationPrefsProvider = FutureProvider<NotificationPreferences>((ref) async {
  return ref.watch(notificationServiceProvider).getPreferences();
});

final nativeBridgeServiceProvider = Provider<NativeBridgeService>((ref) {
  return NativeBridgeService();
});

final capturedDraftsProvider = FutureProvider<List<CapturedNotificationDraft>>((ref) async {
  return ref.watch(nativeBridgeServiceProvider).getPendingCapturedDrafts();
});

final updateCheckServiceProvider = Provider<UpdateCheckService>((ref) {
  return UpdateCheckService(ref.watch(databaseProvider));
});

final excelExportServiceProvider = Provider<ExcelExportService>((ref) {
  return ExcelExportService(
    ref.watch(databaseProvider),
    ref.watch(balanceCalculatorProvider),
    ref.watch(categoryIntelligenceServiceProvider),
    ref.watch(debtServiceProvider),
  );
});

final autoBackupServiceProvider = Provider<AutoBackupService>((ref) {
  return AutoBackupService(
    ref.watch(databaseProvider),
    ref.watch(exportImportServiceProvider),
  );
});

final autoBackupStatusProvider = FutureProvider<AutoBackupStatus>((ref) async {
  return ref.watch(autoBackupServiceProvider).getStatus();
});

final reportPaydayCycleProvider = StateProvider<bool>((ref) => false);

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

final accountBalancesProvider = FutureProvider<Map<String, double>>((ref) async {
  return ref.watch(balanceCalculatorProvider).calculateAllAccountBalances();
});

final accountLockedAmountsProvider = FutureProvider<Map<String, double>>((ref) async {
  return ref.watch(balanceCalculatorProvider).calculateAllAccountLockedAmounts();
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

final allCategoriesProvider = FutureProvider<List<Category>>((ref) async {
  return ref.watch(databaseProvider).getAllCategories();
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

final allRecurringProvider = FutureProvider((ref) async {
  return ref.watch(databaseProvider).getAllRecurring();
});

final budgetsProvider = FutureProvider.family<List<Budget>, BudgetPeriod>((ref, period) async {
  return ref.watch(databaseProvider).getBudgetsForMonth(period.month, period.year);
});

final balanceVisibleProvider = StateProvider<bool>((ref) => false);

final includeUpcomingBillsProvider = StateProvider<bool>((ref) => true);

final lockedPlanIdsProvider = FutureProvider<Set<String>>((ref) async {
  return ref.watch(planServiceProvider).getLockedPlanIds();
});

final planVisualMetaProvider =
    FutureProvider<Map<String, ({String icon, int color})>>((ref) async {
  return ref.watch(planServiceProvider).getPlanVisualMeta();
});

final netWorthHistoryProvider = FutureProvider<List<NetWorthPoint>>((ref) async {
  return ref.watch(balanceCalculatorProvider).getNetWorthHistory(months: 6);
});

final spendingPaceProvider = FutureProvider<SpendingPace>((ref) async {
  return ref.watch(balanceCalculatorProvider).getSpendingPace();
});

final onboardingDoneProvider = FutureProvider<bool>((ref) async {
  final v = await ref.watch(databaseProvider).getSetting('onboarding_done');
  return v == 'true';
});

final pinRequiredProvider = FutureProvider<bool>((ref) async {
  return ref.watch(securityServiceProvider).isPinSet();
});

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier(this._db) : super(ThemeMode.system) {
    _load();
  }

  final AppDatabase _db;

  Future<void> _load() async {
    try {
      final saved = await _db.getSetting('theme_mode');
      if (saved == 'light') {
        state = ThemeMode.light;
      } else if (saved == 'dark') {
        state = ThemeMode.dark;
      } else {
        state = ThemeMode.system;
      }
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final val = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await _db.setSetting('theme_mode', val);
  }
}

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier(ref.watch(databaseProvider));
});

final profileNameProvider = FutureProvider<String>((ref) async {
  final db = ref.watch(databaseProvider);
  final row = await (db.select(db.appSettings)
        ..where((t) => t.key.equals('profile_name')))
      .getSingleOrNull();
  final v = row?.value.trim();
  if (v == null || v.isEmpty) return 'Pengguna';
  return v;
});

void invalidateFinancialData(WidgetRef ref) {
  ref.invalidate(financialSummaryProvider);
  ref.invalidate(accountsProvider);
  ref.invalidate(allAccountsProvider);
  ref.invalidate(accountBalancesProvider);
  ref.invalidate(accountLockedAmountsProvider);
  ref.invalidate(transactionsProvider);
  ref.invalidate(recentTransactionsProvider);
  ref.invalidate(plansProvider);
  ref.invalidate(allCategoriesProvider);
  ref.invalidate(expenseCategoriesProvider);
  ref.invalidate(incomeCategoriesProvider);
  ref.invalidate(insightsProvider);
  ref.invalidate(quickTemplatesProvider);
  ref.invalidate(recurringProvider);
  ref.invalidate(allRecurringProvider);
  ref.invalidate(budgetsProvider);
  ref.invalidate(profileNameProvider);
  ref.invalidate(lockedPlanIdsProvider);
  ref.invalidate(planVisualMetaProvider);
  ref.invalidate(netWorthHistoryProvider);
  ref.invalidate(spendingPaceProvider);
  ref.invalidate(onboardingDoneProvider);
  ref.invalidate(category503020TagsProvider);
  ref.invalidate(categoryKeywordRulesProvider);
  ref.invalidate(debtsProvider);
  ref.invalidate(debtSummaryProvider);
  ref.invalidate(userProfileProvider);
  ref.invalidate(habitStatusProvider);
  ref.invalidate(notificationPrefsProvider);
  ref.invalidate(capturedDraftsProvider);
  ref.invalidate(autoBackupStatusProvider);
}
