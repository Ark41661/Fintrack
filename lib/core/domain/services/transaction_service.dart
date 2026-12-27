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
    if (amount <= 0) throw Exception('Nominal pemasukan harus lebih dari 0');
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

  /// Bagi Gaji / Smart Income Split (ala Monzo Salary Sorter & Bank Jago):
  /// Mencatat pemasukan sekaligus mengalokasikan sebagian ke beberapa Rencana Dana secara atomik.
  Future<String> addIncomeWithSplit({
    required String accountId,
    required double totalAmount,
    required String categoryId,
    required DateTime date,
    String note = '',
    required List<({String planId, double amount})> splits,
  }) async {
    if (totalAmount <= 0) {
      throw Exception('Nominal pemasukan harus lebih dari 0');
    }
    final validSplits = splits.where((s) => s.amount > 0).toList();
    final totalSplit = validSplits.fold<double>(0, (s, x) => s + x.amount);
    if (totalSplit > totalAmount + 0.001) {
      throw Exception('Total alokasi melebihi nominal pemasukan');
    }

    final id = _uuid.v4();
    final now = DateTime.now();
    await _db.transaction(() async {
      await _db.insertTransaction(TransactionsCompanion.insert(
        id: id,
        type: TransactionTypes.income,
        amount: totalAmount,
        accountId: accountId,
        categoryId: Value(categoryId),
        date: date,
        note: Value(note),
        createdAt: now,
      ));

      final today = DateTime(now.year, now.month, now.day);
      for (final split in validSplits) {
        final plan = await _db.getPlanById(split.planId);
        if (plan == null) throw Exception('Rencana dana tidak ditemukan');
        if (plan.status == PlanStatus.completed || plan.status == PlanStatus.cancelled) {
          throw Exception('Rencana "${plan.name}" sudah tidak aktif');
        }
        final newCurrent = plan.currentAmount + split.amount;
        final targetDay =
            DateTime(plan.deadline.year, plan.deadline.month, plan.deadline.day);
        final status = newCurrent >= plan.targetAmount
            ? PlanStatus.funded
            : (targetDay.isBefore(today) ? PlanStatus.overdue : PlanStatus.active);

        await _db.updatePlan(plan.copyWith(
          currentAmount: newCurrent,
          status: status,
        ));
        await _db.insertPlanSource(PlanAllocationSourcesCompanion.insert(
          id: _uuid.v4(),
          planId: plan.id,
          accountId: accountId,
          amount: split.amount,
          allocatedAt: now,
        ));
      }
    });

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
    if (amount <= 0) throw Exception('Nominal pengeluaran harus lebih dari 0');

    final id = _uuid.v4();
    await _db.transaction(() async {
      if (planId != null) {
        final plan = await _db.getPlanById(planId);
        if (plan == null) throw Exception('Rencana dana tidak ditemukan');
        if (plan.currentAmount + 0.001 < amount) {
          throw Exception('Saldo rencana tidak mencukupi');
        }

        // Kurangi sumber alokasi rencana agar tetap sinkron dengan currentAmount.
        final sources = await _db.getPlanSources(planId);
        final ordered = [...sources]..sort((a, b) {
            final aMatch = a.accountId == accountId ? 0 : 1;
            final bMatch = b.accountId == accountId ? 0 : 1;
            if (aMatch != bMatch) return aMatch.compareTo(bMatch);
            return b.allocatedAt.compareTo(a.allocatedAt);
          });

        double remaining = amount;
        for (final src in ordered) {
          if (remaining <= 0.001) break;
          if (src.amount <= remaining + 0.001) {
            remaining -= src.amount;
            await _db.deletePlanSource(src.id);
          } else {
            await _db.updatePlanSourceAmount(src.id, src.amount - remaining);
            remaining = 0;
          }
        }

        final newAmount = (plan.currentAmount - amount).clamp(0.0, double.infinity).toDouble();
        final updated = plan.copyWith(
          currentAmount: newAmount,
          status: newAmount <= 0 ? PlanStatus.completed : plan.status,
          completedAt: newAmount <= 0 ? Value(DateTime.now()) : Value(plan.completedAt),
        );
        await _db.updatePlan(updated);
      }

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
    });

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
    if (amount <= 0) throw Exception('Nominal transfer harus lebih dari 0');
    if (feeAmount < 0) throw Exception('Biaya admin tidak boleh negatif');
    if (fromAccountId == toAccountId) {
      throw Exception('Rekening asal dan tujuan tidak boleh sama');
    }

    final id = _uuid.v4();
    String? feeCategoryId;
    if (feeAmount > 0) {
      final feeCat = await _db.getCategoryByName(
        'Biaya Transaksi/Admin',
        type: CategoryTypes.expense,
      );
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

    final adjCat = await _db.getCategoryByName(
      'Selisih Kas',
      type: CategoryTypes.expense,
    );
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

  Future<void> updateTransaction({
    required String transactionId,
    required String type,
    required String accountId,
    required double amount,
    String? toAccountId,
    String? categoryId,
    double feeAmount = 0,
    required DateTime date,
    String note = '',
  }) async {
    if (type != TransactionTypes.adjustment && amount <= 0) {
      throw Exception('Nominal harus lebih dari 0');
    }
    if (type == TransactionTypes.transfer) {
      if (toAccountId == null || toAccountId.isEmpty) {
        throw Exception('Pilih rekening tujuan');
      }
      if (accountId == toAccountId) {
        throw Exception('Rekening asal dan tujuan tidak boleh sama');
      }
    }

    final existing = await _db.getTransactionById(transactionId);
    if (existing == null) throw Exception('Transaksi tidak ditemukan');

    await _db.transaction(() async {
      // Jika transaksi terhubung ke rencana dan nominal berubah, sesuaikan rencana.
      if (existing.planId != null &&
          existing.type == TransactionTypes.expense &&
          type == TransactionTypes.expense) {
        final plan = await _db.getPlanById(existing.planId!);
        if (plan != null) {
          final delta = existing.amount - amount; // positif => dana kembali ke plan
          if (plan.currentAmount + delta < -0.001) {
            throw Exception('Saldo rencana tidak mencukupi untuk kenaikan nominal ini');
          }
          final newAmount = (plan.currentAmount + delta).clamp(0.0, double.infinity).toDouble();
          final now = DateTime.now();
          final newStatus = newAmount <= 0
              ? PlanStatus.completed
              : (newAmount >= plan.targetAmount
                  ? PlanStatus.funded
                  : (plan.deadline.isBefore(now) ? PlanStatus.overdue : PlanStatus.active));
          await _db.updatePlan(plan.copyWith(
            currentAmount: newAmount,
            status: newStatus,
            completedAt: newAmount <= 0 ? Value(now) : const Value(null),
          ));
        }
      }

      String? resolvedCategoryId = categoryId;
      if (type == TransactionTypes.transfer && feeAmount > 0 && resolvedCategoryId == null) {
        resolvedCategoryId = (await _db.getCategoryByName(
          'Biaya Transaksi/Admin',
          type: CategoryTypes.expense,
        ))
            ?.id;
      }

      await _db.updateTransaction(existing.copyWith(
        type: type,
        accountId: accountId,
        toAccountId: Value(type == TransactionTypes.transfer ? toAccountId : null),
        categoryId: Value(type == TransactionTypes.transfer ? resolvedCategoryId : categoryId),
        amount: amount,
        feeAmount: type == TransactionTypes.transfer ? feeAmount : 0,
        date: date,
        note: note,
      ));
    });
  }

  /// Menghapus transaksi sekaligus memulihkan dana rencana jika transaksi memakai dana rencana.
  Future<bool> deleteTransaction(Transaction tx) async {
    return await _db.transaction(() async {
      final deleted = await _db.deleteTransaction(tx.id);
      if (!deleted) return false;

      if (tx.planId != null && tx.type == TransactionTypes.expense) {
        final plan = await _db.getPlanById(tx.planId!);
        if (plan != null) {
          final restoredAmount = plan.currentAmount + tx.amount;
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final targetDay =
              DateTime(plan.deadline.year, plan.deadline.month, plan.deadline.day);
          final restoredStatus = restoredAmount >= plan.targetAmount
              ? PlanStatus.funded
              : (targetDay.isBefore(today) ? PlanStatus.overdue : PlanStatus.active);

          await _db.updatePlan(plan.copyWith(
            currentAmount: restoredAmount,
            status: restoredStatus,
            completedAt: const Value(null),
          ));
          await _db.insertPlanSource(PlanAllocationSourcesCompanion.insert(
            id: _uuid.v4(),
            planId: plan.id,
            accountId: tx.accountId,
            amount: tx.amount,
            allocatedAt: now,
          ));
        }
      }
      return true;
    });
  }

  Future<int> recordTransaction(TransactionsCompanion tx) async {
    return await _db.insertTransaction(tx);
  }
}
