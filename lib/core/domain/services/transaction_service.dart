import 'package:drift/drift.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';
import 'package:uuid/uuid.dart';

class TransactionService {
  TransactionService(this._db, this._balanceCalc);

  final AppDatabase _db;
  final BalanceCalculator _balanceCalc;
  static const _uuid = Uuid();

  Future<String> addIncome({
    required String accountId,
    required double amount,
    required String categoryId,
    required DateTime date,
    String note = '',
  }) async {
    final id = _uuid.v4();
    await _db.insertTransaction(TransactionsCompanion.insert(
      id: id,
      type: TransactionTypes.income,
      amount: amount,
      accountId: accountId,
      categoryId: Value(categoryId),
      date: date,
      note: Value(note),
      createdAt: DateTime.now(),
    ));
    return id;
  }

  Future<String> addExpense({
    required String accountId,
    required double amount,
    required String categoryId,
    required DateTime date,
    String? planId,
    String note = '',
  }) async {
    if (planId != null) {
      final plan = await _db.getPlanById(planId);
      if (plan == null) throw Exception('Rencana dana tidak ditemukan');
      if (plan.currentAmount < amount) {
        throw Exception('Saldo rencana tidak mencukupi');
      }

      final newAmount = plan.currentAmount - amount;
      final updated = plan.copyWith(
        currentAmount: newAmount,
        status: newAmount <= 0 ? PlanStatus.completed : plan.status,
        completedAt: newAmount <= 0 ? Value(DateTime.now()) : Value(plan.completedAt),
      );
      await _db.updatePlan(updated);
    }

    final id = _uuid.v4();
    await _db.insertTransaction(TransactionsCompanion.insert(
      id: id,
      type: TransactionTypes.expense,
      amount: amount,
      accountId: accountId,
      categoryId: Value(categoryId),
      planId: Value(planId),
      date: date,
      note: Value(note),
      createdAt: DateTime.now(),
    ));
    return id;
  }

  Future<bool> wouldExceedFreeCash({
    required String accountId,
    required double amount,
    String? planId,
  }) async {
    if (planId != null) return false;
    final freeCash = await _balanceCalc.calculateFreeCash();
    return amount > freeCash;
  }

  Future<String> addTransfer({
    required String fromAccountId,
    required String toAccountId,
    required double amount,
    double feeAmount = 0,
    required DateTime date,
    String note = '',
  }) async {
    final id = _uuid.v4();
    String? feeCategoryId;
    if (feeAmount > 0) {
      final feeCat = await _db.getCategoryByName('Biaya Transaksi/Admin');
      feeCategoryId = feeCat?.id;
    }

    await _db.insertTransaction(TransactionsCompanion.insert(
      id: id,
      type: TransactionTypes.transfer,
      amount: amount,
      accountId: fromAccountId,
      toAccountId: Value(toAccountId),
      categoryId: Value(feeCategoryId),
      feeAmount: Value(feeAmount),
      date: date,
      note: Value(note),
      createdAt: DateTime.now(),
    ));
    return id;
  }

  Future<String> adjustBalance({
    required String accountId,
    required double physicalBalance,
    required DateTime date,
    String note = 'Koreksi saldo',
  }) async {
    final calculated = await _balanceCalc.calculateAccountBalance(accountId);
    final difference = physicalBalance - calculated;
    if (difference == 0) throw Exception('Saldo sudah sesuai');

    final adjCat = await _db.getCategoryByName('Selisih Kas');
    final id = _uuid.v4();
    await _db.insertTransaction(TransactionsCompanion.insert(
      id: id,
      type: TransactionTypes.adjustment,
      amount: difference,
      accountId: accountId,
      categoryId: Value(adjCat?.id),
      date: date,
      note: Value(note),
      createdAt: DateTime.now(),
    ));
    return id;
  }

  Future<int> recordTransaction(TransactionsCompanion tx) async {
    return await _db.insertTransaction(tx);
  }
}
