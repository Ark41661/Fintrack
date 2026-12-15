import 'package:drift/drift.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';
import 'package:fintrack/core/domain/services/transaction_service.dart';
import 'package:uuid/uuid.dart';

class PlanService {
  PlanService(this._db, this._balanceCalc, this._transactionService);

  final AppDatabase _db;
  final BalanceCalculator _balanceCalc;
  final TransactionService _transactionService;
  static const _uuid = Uuid();

  Future<String> createPlan({
    required String name,
    required double targetAmount,
    required DateTime deadline,
    String note = '',
  }) async {
    final id = _uuid.v4();
    await _db.insertPlan(PlanAllocationsCompanion.insert(
      id: id,
      name: name,
      targetAmount: targetAmount,
      deadline: deadline,
      note: Value(note),
      createdAt: DateTime.now(),
    ));
    return id;
  }

  Future<void> allocateToPlan({
    required String planId,
    required String accountId,
    required double amount,
  }) async {
    final plan = await _db.getPlanById(planId);
    if (plan == null) throw Exception('Rencana tidak ditemukan');

    final accountBalance = await _balanceCalc.calculateAccountBalance(accountId);
    if (amount > accountBalance) {
      throw Exception('Saldo rekening tidak mencukupi');
    }

    final freeCash = await _balanceCalc.calculateFreeCash();
    if (amount > freeCash) {
      throw Exception('Uang bebas tidak mencukupi untuk dialokasikan');
    }

    final newCurrent = plan.currentAmount + amount;
    final status = newCurrent >= plan.targetAmount
        ? PlanStatus.funded
        : (plan.deadline.isBefore(DateTime.now()) ? PlanStatus.overdue : PlanStatus.active);

    await _db.updatePlan(plan.copyWith(
      currentAmount: newCurrent,
      status: status,
    ));

    await _db.insertPlanSource(PlanAllocationSourcesCompanion.insert(
      id: _uuid.v4(),
      planId: planId,
      accountId: accountId,
      amount: amount,
      allocatedAt: DateTime.now(),
    ));
  }

  Future<void> deallocateFromPlan({
    required String planId,
    required double amount,
  }) async {
    final plan = await _db.getPlanById(planId);
    if (plan == null) throw Exception('Rencana tidak ditemukan');
    if (amount > plan.currentAmount) {
      throw Exception('Jumlah melebihi dana teralokasi');
    }

    final newCurrent = plan.currentAmount - amount;
    String status;
    if (newCurrent <= 0) {
      status = PlanStatus.active;
    } else if (newCurrent >= plan.targetAmount) {
      status = PlanStatus.funded;
    } else {
      status = plan.deadline.isBefore(DateTime.now())
          ? PlanStatus.overdue
          : PlanStatus.active;
    }

    await _db.updatePlan(plan.copyWith(
      currentAmount: newCurrent,
      status: status,
      completedAt: const Value(null),
    ));
  }

  double? recommendedMonthlySaving(double target, double current, DateTime deadline) {
    final now = DateTime.now();
    final monthsLeft = (deadline.year - now.year) * 12 + deadline.month - now.month;
    if (monthsLeft <= 0) return null;
    final remaining = target - current;
    if (remaining <= 0) return 0;
    return remaining / monthsLeft;
  }

  double? recommendedWeeklySaving(double target, double current, DateTime deadline) {
    final monthly = recommendedMonthlySaving(target, current, deadline);
    if (monthly == null) return null;
    return monthly / 4;
  }

  Future<void> updateOverdueStatuses() async {
    final plans = await _db.getAllPlans();
    final now = DateTime.now();
    for (final plan in plans) {
      if ((plan.status == PlanStatus.active || plan.status == PlanStatus.funded) &&
          plan.deadline.isBefore(now) &&
          plan.currentAmount < plan.targetAmount) {
        await _db.updatePlan(plan.copyWith(status: PlanStatus.overdue));
      }
    }
  }

  Future<void> completePlan(String planId) async {
    final plan = await _db.getPlanById(planId);
    if (plan == null) throw Exception('Rencana tidak ditemukan');
    if (plan.currentAmount < plan.targetAmount) {
      throw Exception('Rencana belum mencapai target penuh');
    }

    final sources = await _db.getPlanSources(planId);
    if (sources.isEmpty) throw Exception('Tidak ada sumber dana untuk dicairkan');

    for (final source in sources) {
      await _transactionService.recordTransaction(
        TransactionsCompanion.insert(
          id: _uuid.v4(),
          type: TransactionTypes.expense,
          amount: source.amount,
          accountId: source.accountId,
          categoryId: Value(plan.id),
          date: DateTime.now(),
          note: Value('Pencairan rencana: ${plan.name}'),
          createdAt: DateTime.now(),
        ),
      );
    }

    await _db.updatePlan(plan.copyWith(
      status: PlanStatus.completed,
      completedAt: Value(DateTime.now()),
    ));
  }
}
