import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';
import 'package:fintrack/core/domain/services/plan_service.dart';
import 'package:fintrack/core/domain/services/transaction_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

void main() {
  late AppDatabase db;
  late BalanceCalculator balanceCalc;
  late TransactionService txService;
  late PlanService planService;
  const uuid = Uuid();

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    balanceCalc = BalanceCalculator(db);
    txService = TransactionService(db, balanceCalc);
    planService = PlanService(db, balanceCalc, txService);
  });

  tearDown(() async {
    await db.close();
  });

  Future<String> createAccount({double initial = 5000000}) async {
    final id = uuid.v4();
    await db.insertAccount(AccountsCompanion.insert(
      id: id,
      name: 'BCA',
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
      expect(balance, 5700000);
    });
  });

  group('Plan allocation', () {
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
  });

  group('Expense from plan', () {
    test('spending from plan does not reduce free cash again', () async {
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

      await txService.addExpense(
        accountId: accountId,
        amount: 3000000,
        categoryId: catId,
        date: DateTime.now(),
        planId: planId,
      );

      final freeCashAfter = await balanceCalc.calculateFreeCash();
      final accountBalance = await balanceCalc.calculateAccountBalance(accountId);
      final plan = await db.getPlanById(planId);

      expect(freeCashBefore, freeCashAfter);
      expect(accountBalance, 2000000);
      expect(plan!.status, PlanStatus.completed);
      expect(plan.currentAmount, 0);
    });
  });

  group('Transfer with admin fee', () {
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

      final fromBalance = await balanceCalc.calculateAccountBalance(fromId);
      final toBalance = await balanceCalc.calculateAccountBalance(toId);

      expect(fromBalance, 897500);
      expect(toBalance, 100000);
    });
  });

  group('Balance adjustment', () {
    test('adjustment syncs physical balance', () async {
      final accountId = await createAccount(initial: 500000);

      await txService.adjustBalance(
        accountId: accountId,
        physicalBalance: 485000,
        date: DateTime.now(),
      );

      final balance = await balanceCalc.calculateAccountBalance(accountId);
      expect(balance, 485000);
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

      final freeCashAfter = await balanceCalc.calculateFreeCash();
      final accountAfter = await balanceCalc.calculateAccountBalance(accountId);

      expect(freeCashAfter, freeCashBefore + 500000);
      expect(accountAfter, accountBefore);
    });
  });
}
