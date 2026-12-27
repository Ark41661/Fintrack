import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/auto_backup_service.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';
import 'package:fintrack/core/domain/services/category_intelligence_service.dart';
import 'package:fintrack/core/domain/services/debt_service.dart';
import 'package:fintrack/core/domain/services/excel_export_service.dart';
import 'package:fintrack/core/domain/services/export_import_service.dart';
import 'package:fintrack/core/domain/services/habit_service.dart';
import 'package:fintrack/core/domain/services/insight_engine.dart';
import 'package:fintrack/core/domain/services/native_bridge_service.dart';
import 'package:fintrack/core/domain/services/pdf_report_service.dart';
import 'package:fintrack/core/domain/services/plan_service.dart';
import 'package:fintrack/core/domain/services/security_service.dart';
import 'package:fintrack/core/domain/services/smart_input_parser.dart';
import 'package:fintrack/core/domain/services/transaction_service.dart';
import 'package:fintrack/core/domain/services/update_check_service.dart';
import 'package:fintrack/core/domain/services/wealth_analytics_service.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

void main() {
  late AppDatabase db;
  late BalanceCalculator balanceCalc;
  late TransactionService txService;
  late PlanService planService;
  late ExportImportService exportImport;
  late InsightEngine insightEngine;
  late CategoryIntelligenceService catIntel;
  late SmartInputParser smartParser;
  late DebtService debtService;
  late PdfReportService pdfService;
  late HabitService habitService;
  const uuid = Uuid();

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    balanceCalc = BalanceCalculator(db);
    txService = TransactionService(db, balanceCalc);
    planService = PlanService(db, balanceCalc, txService);
    exportImport = ExportImportService(db);
    insightEngine = InsightEngine(db, balanceCalc);
    catIntel = CategoryIntelligenceService(db);
    smartParser = SmartInputParser(catIntel);
    debtService = DebtService(db, txService);
    pdfService = PdfReportService(db, balanceCalc, catIntel);
    habitService = HabitService(db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<String> createAccount({String name = 'BCA', double initial = 5000000}) async {
    final id = uuid.v4();
    await db.insertAccount(AccountsCompanion.insert(
      id: id,
      name: name,
      type: AccountTypes.bank,
      initialBalance: Value(initial),
      createdAt: DateTime.now(),
    ));
    return id;
  }

  Future<String> getExpenseCategoryId() async {
    final cats = await db.getCategoriesByType(CategoryTypes.expense);
    return cats.first.id;
  }

  group('BalanceCalculator', () {
    test('calculates account balance from transactions', () async {
      final accountId = await createAccount();
      final catId = await getExpenseCategoryId();

      await txService.addIncome(
        accountId: accountId,
        amount: 1000000,
        categoryId: catId,
        date: DateTime.now(),
      );
      await txService.addExpense(
        accountId: accountId,
        amount: 300000,
        categoryId: catId,
        date: DateTime.now(),
      );

      final balance = await balanceCalc.calculateAccountBalance(accountId);
      final batchBalances = await balanceCalc.calculateAllAccountBalances();
      expect(balance, 5700000);
      expect(batchBalances[accountId], 5700000);
    });
  });

  group('Plan allocation & over-allocation guard', () {
    test('allocation reduces free cash but not account balance', () async {
      final accountId = await createAccount(initial: 5000000);
      final planId = await planService.createPlan(
        name: 'Uang Kuliah',
        targetAmount: 3000000,
        deadline: DateTime.now().add(const Duration(days: 90)),
      );

      await planService.allocateToPlan(
        planId: planId,
        accountId: accountId,
        amount: 3000000,
      );

      final accountBalance = await balanceCalc.calculateAccountBalance(accountId);
      final freeCash = await balanceCalc.calculateFreeCash();
      final allocated = await balanceCalc.calculateAllocatedFunds();

      expect(accountBalance, 5000000);
      expect(allocated, 3000000);
      expect(freeCash, 2000000);
    });

    test('blocks per-account over-allocation even when global free cash is sufficient', () async {
      final accA = await createAccount(name: 'BCA', initial: 1000000);
      await createAccount(name: 'GoPay', initial: 1000000);

      final plan1 = await planService.createPlan(
        name: 'Rencana 1',
        targetAmount: 1000000,
        deadline: DateTime.now().add(const Duration(days: 30)),
      );
      final plan2 = await planService.createPlan(
        name: 'Rencana 2',
        targetAmount: 1000000,
        deadline: DateTime.now().add(const Duration(days: 30)),
      );

      await planService.allocateToPlan(planId: plan1, accountId: accA, amount: 1000000);

      // BCA sudah 100% terkunci, meski GoPay masih bebas Rp 1jt.
      await expectLater(
        planService.allocateToPlan(planId: plan2, accountId: accA, amount: 500000),
        throwsException,
      );
    });

    test('completePlan after deallocate + reallocate does NOT double-deduct and sets valid categoryId + planId', () async {
      final accId = await createAccount(initial: 2000000);
      final planId = await planService.createPlan(
        name: 'Laptop Baru',
        targetAmount: 1000000,
        deadline: DateTime.now().add(const Duration(days: 60)),
      );

      await planService.allocateToPlan(planId: planId, accountId: accId, amount: 1000000);
      await planService.deallocateFromPlan(planId: planId, amount: 400000);
      await planService.allocateToPlan(planId: planId, accountId: accId, amount: 400000);

      await planService.completePlan(planId);

      final balanceAfter = await balanceCalc.calculateAccountBalance(accId);
      final lockedAfter = await balanceCalc.calculateAccountLockedAmount(accId);
      final planAfter = await db.getPlanById(planId);
      final txs = await db.getAllTransactions();

      expect(balanceAfter, 1000000); // tepat berkurang 1.000.000, BUKAN 1.400.000
      expect(lockedAfter, 0);
      expect(planAfter!.status, PlanStatus.completed);
      expect(planAfter.currentAmount, 0);
      expect(txs.length, 1);
      expect(txs.first.planId, planId);
      expect(txs.first.categoryId, isNot(planId));
      expect(txs.first.categoryId, isNotNull);
    });

    test('recommended saving handles same-month and overdue deadlines accurately', () {
      final in15Days = DateTime.now().add(const Duration(days: 15));
      final overdue = DateTime.now().subtract(const Duration(days: 2));

      expect(planService.recommendedMonthlySaving(1000000, 0, in15Days), 1000000);
      expect(planService.recommendedWeeklySaving(1000000, 0, in15Days), closeTo(466666, 5000));
      expect(planService.recommendedMonthlySaving(1000000, 0, overdue), isNull);
    });
  });

  group('Expense from plan & delete/update restoration', () {
    test('spending from plan does not reduce free cash again, and deleting restores plan', () async {
      final accountId = await createAccount(initial: 5000000);
      final catId = await getExpenseCategoryId();
      final planId = await planService.createPlan(
        name: 'Uang Kuliah',
        targetAmount: 3000000,
        deadline: DateTime.now().add(const Duration(days: 90)),
      );

      await planService.allocateToPlan(
        planId: planId,
        accountId: accountId,
        amount: 3000000,
      );

      final freeCashBefore = await balanceCalc.calculateFreeCash();

      final txId = await txService.addExpense(
        accountId: accountId,
        amount: 3000000,
        categoryId: catId,
        date: DateTime.now(),
        planId: planId,
      );

      expect(await balanceCalc.calculateFreeCash(), freeCashBefore);
      expect(await balanceCalc.calculateAccountBalance(accountId), 2000000);
      expect((await db.getPlanById(planId))!.status, PlanStatus.completed);
      expect((await db.getPlanById(planId))!.currentAmount, 0);

      // Hapus transaksi -> saldo rekening & rencana harus kembali!
      final tx = await db.getTransactionById(txId);
      await txService.deleteTransaction(tx!);

      expect(await balanceCalc.calculateAccountBalance(accountId), 5000000);
      final restoredPlan = await db.getPlanById(planId);
      expect(restoredPlan!.currentAmount, 3000000);
      expect(restoredPlan.status, PlanStatus.funded);
      expect(await balanceCalc.calculateFreeCash(), 2000000);
    });

    test('updateTransaction modifies amount and reflects in balance', () async {
      final accountId = await createAccount(initial: 1000000);
      final catId = await getExpenseCategoryId();

      final txId = await txService.addExpense(
        accountId: accountId,
        amount: 100000,
        categoryId: catId,
        date: DateTime.now(),
        note: 'Makan',
      );
      expect(await balanceCalc.calculateAccountBalance(accountId), 900000);

      await txService.updateTransaction(
        transactionId: txId,
        type: TransactionTypes.expense,
        accountId: accountId,
        categoryId: catId,
        amount: 250000,
        date: DateTime.now(),
        note: 'Makan Besar',
      );
      expect(await balanceCalc.calculateAccountBalance(accountId), 750000);
      expect((await db.getTransactionById(txId))!.note, 'Makan Besar');
    });
  });

  group('Transfer, adjustment, categories & export/import', () {
    test('transfer deducts amount+fee from source, amount to destination', () async {
      final fromId = await createAccount(initial: 1000000);
      final toId = await createAccount(initial: 0);

      await txService.addTransfer(
        fromAccountId: fromId,
        toAccountId: toId,
        amount: 100000,
        feeAmount: 2500,
        date: DateTime.now(),
      );

      expect(await balanceCalc.calculateAccountBalance(fromId), 897500);
      expect(await balanceCalc.calculateAccountBalance(toId), 100000);
    });

    test('adjustment syncs physical balance', () async {
      final accountId = await createAccount(initial: 500000);

      await txService.adjustBalance(
        accountId: accountId,
        physicalBalance: 485000,
        date: DateTime.now(),
      );

      expect(await balanceCalc.calculateAccountBalance(accountId), 485000);
    });

    test('getCategoryByName handles duplicate Lainnya across expense and income safely', () async {
      final exp = await db.getCategoryByName('Lainnya', type: CategoryTypes.expense);
      final inc = await db.getCategoryByName('Lainnya', type: CategoryTypes.income);
      final any = await db.getCategoryByName('Lainnya');

      expect(exp, isNotNull);
      expect(exp!.type, CategoryTypes.expense);
      expect(inc, isNotNull);
      expect(inc!.type, CategoryTypes.income);
      expect(any, isNotNull);
    });

    test('JSON export/import preserves inactive recurring and settings', () async {
      final accId = await createAccount(name: 'Dompet, Utama', initial: 500000);
      await db.setSetting('profile_name', 'Daffa');
      await db.insertRecurring(RecurringTransactionsCompanion.insert(
        id: uuid.v4(),
        name: 'Netflix Nonaktif',
        amount: 54000,
        type: TransactionTypes.expense,
        accountId: accId,
        dayOfMonth: 10,
        isActive: const Value(false),
        createdAt: DateTime.now(),
      ));

      final exported = await exportImport.exportToJson();
      await exportImport.importFromJson(exported, backup: false);

      expect(await db.getSetting('profile_name'), 'Daffa');
      final allRec = await db.getAllRecurring();
      expect(allRec.length, 1);
      expect(allRec.first.isActive, false);
    });

    test('InsightEngine formats currency and runs without errors', () async {
      final accId = await createAccount(initial: 1000000);
      final planId = await planService.createPlan(
        name: 'Target',
        targetAmount: 950000,
        deadline: DateTime.now().add(const Duration(days: 10)),
      );
      await planService.allocateToPlan(planId: planId, accountId: accId, amount: 950000);

      final insights = await insightEngine.generateInsights();
      expect(insights, isNotEmpty);
      expect(insights.any((i) => i.message.contains('Rp 50.000')), isTrue);
    });
  });

  group('Deallocate plan', () {
    test('deallocate increases free cash without account mutation', () async {
      final accountId = await createAccount(initial: 5000000);
      final planId = await planService.createPlan(
        name: 'Dana Darurat',
        targetAmount: 1000000,
        deadline: DateTime.now().add(const Duration(days: 30)),
      );

      await planService.allocateToPlan(
        planId: planId,
        accountId: accountId,
        amount: 500000,
      );

      final freeCashBefore = await balanceCalc.calculateFreeCash();
      final accountBefore = await balanceCalc.calculateAccountBalance(accountId);

      await planService.deallocateFromPlan(planId: planId, amount: 500000);

      expect(await balanceCalc.calculateFreeCash(), freeCashBefore + 500000);
      expect(await balanceCalc.calculateAccountBalance(accountId), accountBefore);
      expect(await balanceCalc.calculateAccountLockedAmount(accountId), 0);
    });
  });

  group('Obsidian Wealth Tier-1 features', () {
    test('True Safe-to-Spend deducts unpaid recurring bills until paid', () async {
      final accId = await createAccount(initial: 3000000);
      final catId = await getExpenseCategoryId();
      await db.insertRecurring(RecurringTransactionsCompanion.insert(
        id: uuid.v4(),
        name: 'Kos Bulanan',
        amount: 1200000,
        type: TransactionTypes.expense,
        accountId: accId,
        dayOfMonth: 25,
        createdAt: DateTime.now(),
      ));

      final before = await balanceCalc.getFinancialSummary();
      expect(before.upcomingBillsAmount, 1200000);
      expect(before.freeCash, 3000000);
      expect(before.trueFreeCash, 1800000);

      // Bayar tagihan
      await txService.addExpense(
        accountId: accId,
        amount: 1200000,
        categoryId: catId,
        date: DateTime.now(),
        note: 'Tagihan rutin: Kos Bulanan',
      );

      final after = await balanceCalc.getFinancialSummary();
      expect(after.upcomingBillsAmount, 0);
      expect(after.trueFreeCash, 1800000);
    });

    test('Salary Sorter (addIncomeWithSplit) atomically records income and splits to plans', () async {
      final accId = await createAccount(initial: 0);
      final incCats = await db.getCategoriesByType(CategoryTypes.income);
      final p1 = await planService.createPlan(
        name: 'Dana Darurat',
        targetAmount: 5000000,
        deadline: DateTime.now().add(const Duration(days: 90)),
      );
      final p2 = await planService.createPlan(
        name: 'Liburan',
        targetAmount: 3000000,
        deadline: DateTime.now().add(const Duration(days: 90)),
      );

      await txService.addIncomeWithSplit(
        accountId: accId,
        totalAmount: 10000000,
        categoryId: incCats.first.id,
        date: DateTime.now(),
        note: 'Gaji Desember',
        splits: [
          (planId: p1, amount: 2000000),
          (planId: p2, amount: 1000000),
        ],
      );

      expect(await balanceCalc.calculateAccountBalance(accId), 10000000);
      expect(await balanceCalc.calculateAllocatedFunds(), 3000000);
      expect(await balanceCalc.calculateFreeCash(), 7000000);
      expect((await db.getPlanById(p1))!.currentAmount, 2000000);
      expect((await db.getPlanById(p2))!.currentAmount, 1000000);
    });

    test('cancelPlan releases locked funds and clears lock state', () async {
      final accId = await createAccount(initial: 2000000);
      final planId = await planService.createPlan(
        name: 'Gadget',
        targetAmount: 1000000,
        deadline: DateTime.now().add(const Duration(days: 30)),
        initialDeposit: 600000,
        accountId: accId,
      );
      await planService.setPlanLocked(planId, true);
      expect(await planService.isPlanLocked(planId), isTrue);
      expect(await balanceCalc.calculateFreeCash(), 1400000);

      await planService.cancelPlan(planId);
      final cancelled = await db.getPlanById(planId);
      expect(cancelled!.status, PlanStatus.cancelled);
      expect(cancelled.currentAmount, 0);
      expect(await planService.isPlanLocked(planId), isFalse);
      expect(await balanceCalc.calculateFreeCash(), 2000000);
      expect(await balanceCalc.calculateAccountLockedAmount(accId), 0);
    });

    test('copyBudgetsFromMonth copies without duplicates and SpendingPace computes delta', () async {
      final accId = await createAccount(initial: 5000000);
      final catId = await getExpenseCategoryId();
      final now = DateTime.now();
      final prev = DateTime(now.year, now.month - 1, 1);

      await db.upsertBudget(BudgetsCompanion.insert(
        id: uuid.v4(),
        categoryId: catId,
        amount: 1000000,
        month: prev.month,
        year: prev.year,
      ));

      final copied1 = await db.copyBudgetsFromMonth(
        fromMonth: prev.month,
        fromYear: prev.year,
        toMonth: now.month,
        toYear: now.year,
      );
      final copied2 = await db.copyBudgetsFromMonth(
        fromMonth: prev.month,
        fromYear: prev.year,
        toMonth: now.month,
        toYear: now.year,
      );
      expect(copied1, 1);
      expect(copied2, 0);

      await txService.addExpense(
        accountId: accId,
        amount: 200000,
        categoryId: catId,
        date: now,
      );
      final pace = await balanceCalc.getSpendingPace(forMonth: now);
      expect(pace.hasBudget, isTrue);
      expect(pace.totalBudget, 1000000);
      expect(pace.totalSpent, 200000);

      final nw = await balanceCalc.getNetWorthHistory(months: 6);
      expect(nw.length, 6);
      expect(nw.last.netWorth, 4800000);
    });

    test('Custom Category CRUD & Calculator Expression Evaluator', () async {
      final customId = uuid.v4();
      await db.insertCategory(CategoriesCompanion.insert(
        id: customId,
        name: 'Kopi Spesialti',
        type: CategoryTypes.expense,
        icon: const Value('coffee'),
        color: const Value(0xFF059669),
      ));
      await db.setCategoryArchived(customId, true);
      final activeExp = await db.getCategoriesByType(CategoryTypes.expense);
      expect(activeExp.any((c) => c.id == customId), isFalse);

      expect(evaluateAmountExpression('25000+12500'), 37500);
      expect(evaluateAmountExpression('50000×2-10000'), 90000);
      expect(evaluateAmountExpression('100000÷4'), 25000);
    });
  });

  group('Smart Categories, Smart Input, Debts, and PDF Statement', () {
    test('Emoji encoding/decoding and 50/30/20 calculation + custom overrides', () async {
      final enc = encodeEmojiIcon('🍜');
      expect(isEmojiIcon(enc), isTrue);
      expect(extractEmoji(enc), '🍜');
      expect(isEmojiIcon('restaurant'), isFalse);

      final accId = await createAccount(initial: 0);
      final cats = await db.getAllCategories();
      final incCat = cats.firstWhere((c) => c.type == CategoryTypes.income);
      final makanCat = cats.firstWhere(
        (c) => c.type == CategoryTypes.expense && c.name.toLowerCase().contains('makan'),
      );
      final hiburanCat = cats.firstWhere(
        (c) => c.type == CategoryTypes.expense && c.name.toLowerCase().contains('hiburan'),
      );

      await txService.addIncome(
        accountId: accId,
        amount: 10000000,
        categoryId: incCat.id,
        date: DateTime.now(),
      );
      await txService.addExpense(
        accountId: accId,
        amount: 5000000,
        categoryId: makanCat.id,
        date: DateTime.now(),
      );
      await txService.addExpense(
        accountId: accId,
        amount: 3000000,
        categoryId: hiburanCat.id,
        date: DateTime.now(),
      );

      final txs = await db.getAllTransactions();
      final rule = catIntel.calculate503020(
        transactions: txs,
        categories: cats,
        overrides: {},
      );
      expect(rule.basisIsIncome, isTrue);
      expect(rule.needsAmount, 5000000);
      expect(rule.wantsAmount, 3000000);
      expect(rule.savingsAmount, 2000000);
      expect(rule.needsPct, closeTo(50, 0.1));
      expect(rule.wantsPct, closeTo(30, 0.1));
      expect(rule.savingsPct, closeTo(20, 0.1));

      // Custom bucket override persistence
      await catIntel.setCategoryBucket(hiburanCat.id, BudgetBucket.needs);
      final overrides = await catIntel.getBucketOverrides();
      expect(overrides[hiburanCat.id], BudgetBucket.needs);
    });

    test('Offline auto-categorization and Safe Merge Category', () async {
      final cats = await db.getAllCategories();
      final suggestedMakan = catIntel.suggestCategory(
        note: 'Kopi Kenangan pagi',
        categories: cats,
        txType: CategoryTypes.expense,
      );
      expect(suggestedMakan?.name.toLowerCase(), contains('makan'));

      final suggestedTransport = catIntel.suggestCategory(
        note: 'Bensin Pertalite 50rb',
        categories: cats,
        txType: CategoryTypes.expense,
      );
      expect(suggestedTransport?.name.toLowerCase(), contains('transport'));

      // Safe Merge
      final accId = await createAccount(initial: 1000000);
      final tempCatId = uuid.v4();
      await db.insertCategory(CategoriesCompanion.insert(
        id: tempCatId,
        name: 'Jajan Sore',
        type: CategoryTypes.expense,
      ));
      await txService.addExpense(
        accountId: accId,
        amount: 25000,
        categoryId: tempCatId,
        date: DateTime.now(),
      );

      final moved = await catIntel.mergeAndArchiveCategory(
        fromCategoryId: tempCatId,
        toCategoryId: suggestedMakan!.id,
      );
      expect(moved, 1);
      final archivedCat = await db.getCategoryById(tempCatId);
      expect(archivedCat!.isArchived, isTrue);
      final txs = await db.getAllTransactions();
      expect(txs.first.categoryId, suggestedMakan.id);
    });

    test('SmartInputParser parses Indonesian natural language transactions', () async {
      await createAccount(name: 'Bank BCA', initial: 5000000);
      await createAccount(name: 'GoPay', initial: 500000);
      final accounts = await db.getActiveAccounts();
      final categories = await db.getAllCategories();

      final p1 = smartParser.parse(
        'Makan siang 35rb gopay',
        accounts: accounts,
        categories: categories,
      );
      expect(p1, isNotNull);
      expect(p1!.type, TransactionTypes.expense);
      expect(p1.amount, 35000);
      expect(p1.account!.name, 'GoPay');
      expect(p1.category!.name.toLowerCase(), contains('makan'));
      expect(p1.note, 'Makan siang');

      final p2 = smartParser.parse(
        'Gaji +8.5jt bca',
        accounts: accounts,
        categories: categories,
      );
      expect(p2, isNotNull);
      expect(p2!.type, TransactionTypes.income);
      expect(p2.amount, 8500000);
      expect(p2.account!.name, 'Bank BCA');

      final p3 = smartParser.parse(
        'Bensin 50k',
        accounts: accounts,
        categories: categories,
      );
      expect(p3, isNotNull);
      expect(p3!.amount, 50000);
      expect(p3.category!.name.toLowerCase(), contains('transport'));
    });

    test('DebtService tracks receivable/payable & settles into real transactions', () async {
      final accId = await createAccount(name: 'BCA', initial: 1000000);
      final piutangId = await debtService.addDebt(
        personName: 'Budi',
        type: DebtTypes.receivable,
        totalAmount: 200000,
        note: 'Talangan makan',
      );
      final hutangId = await debtService.addDebt(
        personName: 'Rina',
        type: DebtTypes.payable,
        totalAmount: 150000,
      );

      final s1 = await debtService.getSummary();
      expect(s1.totalReceivableRemaining, 200000);
      expect(s1.totalPayableRemaining, 150000);
      expect(s1.activeCount, 2);

      // Partial payment of piutang -> adds real income to BCA
      await debtService.recordPayment(
        debtId: piutangId,
        amount: 100000,
        accountId: accId,
        recordInTransactions: true,
      );
      expect(await balanceCalc.calculateAccountBalance(accId), 1100000);

      // Full payment of hutang -> adds real expense to BCA
      await debtService.recordPayment(
        debtId: hutangId,
        amount: 150000,
        accountId: accId,
        recordInTransactions: true,
      );
      expect(await balanceCalc.calculateAccountBalance(accId), 950000);

      final s2 = await debtService.getSummary();
      expect(s2.totalReceivableRemaining, 100000);
      expect(s2.totalPayableRemaining, 0);
      expect(s2.activeCount, 1);
      expect(s2.settledCount, 1);
    });

    test('PdfReportService generates valid PDF bytes offline', () async {
      final accId = await createAccount(name: 'BCA', initial: 2000000);
      final catId = await getExpenseCategoryId();
      await txService.addExpense(
        accountId: accId,
        amount: 75000,
        categoryId: catId,
        date: DateTime.now(),
        note: 'Makan siang kantor',
      );

      final bytes = await pdfService.buildStatementBytes(
        periodLabel: 'Desember 2026',
      );
      expect(bytes.length, greaterThan(500));
      // Valid PDF magic header "%PDF-"
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });
  });

  group('Anti-Forget, Extended Catat Kilat Auto-Learn, Debt Wallet & Edit', () {
    test('Extended Indonesian dictionary detects kebab/seblak/barbershop and auto-learns unknown words', () async {
      await createAccount(name: 'GoPay', initial: 500000);
      final accounts = await db.getActiveAccounts();
      final categories = await db.getAllCategories();

      final kebab = smartParser.parse('Kebab 25rb gopay', accounts: accounts, categories: categories);
      expect(kebab, isNotNull);
      expect(kebab!.amount, 25000);
      expect(kebab.category!.name.toLowerCase(), contains('makan'));

      final seblak = smartParser.parse('Seblak ceker 18k', accounts: accounts, categories: categories);
      expect(seblak!.category!.name.toLowerCase(), contains('makan'));

      final cukur = smartParser.parse('Barbershop 40rb', accounts: accounts, categories: categories);
      expect(cukur!.category!.name.toLowerCase(), contains('belanja'));

      // Auto-learn an arbitrary brand name
      final hiburanCat = categories.firstWhere(
        (c) => c.type == CategoryTypes.expense && c.name.toLowerCase().contains('hiburan'),
      );
      await catIntel.learnFromNote(note: 'Zorblax Arena', categoryId: hiburanCat.id);
      final rules = await catIntel.getCustomKeywordRules();
      final learned = smartParser.parse(
        'Zorblax 75rb',
        accounts: accounts,
        categories: categories,
        customKeywordRules: rules,
      );
      expect(learned!.category!.id, hiburanCat.id);
    });

    test('DebtService supports initial wallet mutation and full updateDebt editing', () async {
      final gopayId = await createAccount(name: 'GoPay', initial: 500000);
      final bcaId = await createAccount(name: 'BCA', initial: 2000000);

      // Lending money (Piutang) from GoPay deducts GoPay balance immediately
      final debtId = await debtService.addDebt(
        personName: 'Andi',
        type: DebtTypes.receivable,
        totalAmount: 120000,
        accountId: gopayId,
        recordInitialTransaction: true,
        note: 'Talangan kebab & kopi',
      );
      expect(await balanceCalc.calculateAccountBalance(gopayId), 380000);

      // Edit debt record (name, amount, wallet)
      await debtService.updateDebt(
        debtId: debtId,
        personName: 'Andi Pratama',
        type: DebtTypes.receivable,
        totalAmount: 150000,
        accountId: bcaId,
        note: 'Revisi talangan',
      );

      final updated = (await debtService.getAllDebts()).firstWhere((d) => d.id == debtId);
      expect(updated.personName, 'Andi Pratama');
      expect(updated.totalAmount, 150000);
      expect(updated.accountId, bcaId);
      expect(updated.accountName, 'BCA');
    });

    test('HabitService tracks UserProfile, No-Spend Day, and consecutive Logging Streak', () async {
      await habitService.saveUserProfile(const UserProfileData(
        name: 'Daffa',
        avatarColorHex: 0xFF059669,
        paydayOfMonth: 25,
        savingsTargetPct: 30,
        avatarEmoji: '🚀',
        tagline: 'Dana Darurat 12 Bulan',
      ));
      final loaded = await habitService.getUserProfile();
      expect(loaded.name, 'Daffa');
      expect(loaded.paydayOfMonth, 25);
      expect(loaded.savingsTargetPct, 30);
      expect(loaded.avatarEmoji, '🚀');

      final now = DateTime(2026, 12, 27, 12, 0);
      final yesterday = now.subtract(const Duration(days: 1));
      final accId = await createAccount(initial: 1000000);
      final catId = await getExpenseCategoryId();

      // Transaction yesterday + No-Spend Day today => 2-day streak!
      await txService.addExpense(
        accountId: accId,
        amount: 30000,
        categoryId: catId,
        date: yesterday,
      );
      final beforeToday = await habitService.getHabitStatus(nowOverride: now);
      expect(beforeToday.needsCheckInToday, isTrue);
      expect(beforeToday.currentStreak, 1);

      await habitService.markNoSpendDay(now);
      final afterToday = await habitService.getHabitStatus(nowOverride: now);
      expect(afterToday.needsCheckInToday, isFalse);
      expect(afterToday.markedNoSpendToday, isTrue);
      expect(afterToday.currentStreak, 2);
    });

    test('NativeBridgeService parses Indonesian bank & e-wallet notifications offline', () {
      final qris = NativeBridgeService.parseBankNotification(
        id: 'n1',
        packageName: 'com.gojek.app',
        title: 'Pembayaran GoPay Berhasil',
        body: 'Kamu membayar Rp 25.000 di Kebab Baba Rafi menggunakan QRIS.',
        timestampMs: 1700000000000,
      );
      expect(qris, isNotNull);
      expect(qris!.amount, 25000);
      expect(qris.type, TransactionTypes.expense);
      expect(qris.sourceLabel, 'GoPay');
      expect(qris.suggestedNote, contains('Kebab Baba Rafi'));

      final incoming = NativeBridgeService.parseBankNotification(
        id: 'n2',
        packageName: 'com.bca',
        title: 'Dana Masuk BCA',
        body: 'Transfer masuk Rp1.500.000,00 berhasil diterima.',
        timestampMs: 1700000001000,
      );
      expect(incoming, isNotNull);
      expect(incoming!.amount, 1500000);
      expect(incoming.type, TransactionTypes.income);
      expect(incoming.sourceLabel, 'BCA');

      expect(UpdateCheckService.isNewerVersion('v1.2.0', '1.1.0'), isTrue);
      expect(UpdateCheckService.isNewerVersion('1.1.0', '1.1.0'), isFalse);
      expect(UpdateCheckService.isNewerVersion('1.0.9', '1.1.0'), isFalse);
    });

    test('SecurityService persists Auto-Lock grace period & Privacy Screen flag', () async {
      final sec = SecurityService(db);
      expect(await sec.getAutoLockSeconds(), 30);
      expect(await sec.isPrivacyScreenEnabled(), isFalse);

      await sec.setAutoLockSeconds(60);
      await sec.setPrivacyScreenEnabled(true);
      expect(await sec.getAutoLockSeconds(), 60);
      expect(await sec.isPrivacyScreenEnabled(), isTrue);
      expect(SecurityService.autoLockLabel(60), 'Setelah 1 menit');
    });
  });

  group('v1.2.0 Payday Cycle, #Hashtags, Runway, Health Score, Excel & Encrypted Backup', () {
    test('Payday cycle range resolves 25th-to-24th window accurately', () {
      final cal = WealthAnalyticsService.resolvePeriodRange(
        year: 2026,
        month: 12,
        usePaydayCycle: false,
        paydayOfMonth: 25,
      );
      expect(cal.start, DateTime(2026, 12, 1));
      expect(cal.endExclusive, DateTime(2027, 1, 1));
      expect(cal.isPaydayCycle, isFalse);

      final payday = WealthAnalyticsService.resolvePeriodRange(
        year: 2026,
        month: 12,
        usePaydayCycle: true,
        paydayOfMonth: 25,
      );
      expect(payday.start, DateTime(2026, 11, 25));
      expect(payday.endExclusive, DateTime(2026, 12, 25));
      expect(payday.isPaydayCycle, isTrue);
      expect(payday.contains(DateTime(2026, 11, 26)), isTrue);
      expect(payday.contains(DateTime(2026, 12, 24)), isTrue);
      expect(payday.contains(DateTime(2026, 12, 25)), isFalse);
    });

    test('#Hashtag extraction & project summary + Runway & Health Score (0-100)', () async {
      final accId = await createAccount(name: 'BCA', initial: 0);
      final cats = await db.getAllCategories();
      final incCat = cats.firstWhere((c) => c.type == CategoryTypes.income);
      final expCat = cats.firstWhere((c) => c.type == CategoryTypes.expense);

      final now = DateTime(2026, 12, 15, 10, 0);
      await txService.addIncome(
        accountId: accId,
        amount: 10000000,
        categoryId: incCat.id,
        date: DateTime(2026, 12, 1),
        note: 'Gaji Desember',
      );
      await txService.addExpense(
        accountId: accId,
        amount: 600000,
        categoryId: expCat.id,
        date: DateTime(2026, 12, 5),
        note: 'Hotel Bali #liburanBali #reimburse',
      );
      await txService.addExpense(
        accountId: accId,
        amount: 400000,
        categoryId: expCat.id,
        date: DateTime(2026, 12, 6),
        note: 'Tiket Pesawat #liburanBali',
      );

      final txs = await db.getAllTransactions();
      final tags = WealthAnalyticsService.summarizeTags(txs);
      expect(tags.first.tag, '#liburanbali');
      expect(tags.first.totalExpense, 1000000);
      expect(tags.first.txCount, 2);

      final summary = await balanceCalc.getFinancialSummary();
      final runway = WealthAnalyticsService.calculateRunway(
        summary: summary,
        allTransactions: txs,
        paydayOfMonth: 25,
        nowOverride: now,
      );
      expect(runway.daysUntilPayday, 10);
      expect(runway.risk, RunwayRisk.safe);
      expect(runway.safeDailyAllowance, closeTo(900000, 1));

      final rule = catIntel.calculate503020(
        transactions: txs,
        categories: cats,
        overrides: {},
      );
      final health = WealthAnalyticsService.calculateHealthScore(
        summary: summary,
        rule503020: rule,
        targetSavingsRatePct: 20,
      );
      expect(health.totalScore, greaterThanOrEqualTo(80));
      expect(health.pillars.length, 4);
    });

    test('ExcelExportService builds valid 4-sheet OOXML .xlsx archive offline', () async {
      final accId = await createAccount(name: 'BCA', initial: 3000000);
      final expCatId = await getExpenseCategoryId();
      await txService.addExpense(
        accountId: accId,
        amount: 55000,
        categoryId: expCatId,
        date: DateTime.now(),
        note: 'Kebab & kopi #jajan',
      );
      await debtService.addDebt(
        personName: 'Budi',
        type: DebtTypes.receivable,
        totalAmount: 50000,
      );

      final excelSvc = ExcelExportService(db, balanceCalc, catIntel, debtService);
      final bytes = await excelSvc.buildWorkbookBytes(periodLabel: 'Desember 2026');
      expect(bytes.length, greaterThan(500));
      // ZIP header "PK"
      expect(bytes[0], 0x50);
      expect(bytes[1], 0x4B);

      final decoded = ZipDecoder().decodeBytes(bytes);
      final names = decoded.files.map((f) => f.name).toSet();
      expect(names.contains('xl/workbook.xml'), isTrue);
      expect(names.contains('xl/worksheets/sheet1.xml'), isTrue);
      expect(names.contains('xl/worksheets/sheet2.xml'), isTrue);
      expect(names.contains('xl/worksheets/sheet3.xml'), isTrue);
      expect(names.contains('xl/worksheets/sheet4.xml'), isTrue);
    });

    test('AutoBackupService encrypts & decrypts JSON backups and rejects wrong passwords', () {
      const plain = '{"version":2,"accounts":[{"name":"BCA"}]}';
      final enc = AutoBackupService.encryptJsonPayload(plain, 'rahasia123');
      expect(AutoBackupService.isEncryptedBackupContent(enc), isTrue);
      expect(enc.contains('BCA'), isFalse);

      final decrypted = AutoBackupService.decryptJsonPayload(enc, 'rahasia123');
      expect(decrypted, plain);

      expect(
        () => AutoBackupService.decryptJsonPayload(enc, 'salah999'),
        throwsException,
      );
    });
  });
}
