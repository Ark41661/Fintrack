import 'dart:convert';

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
  static const _lockedPlansKey = 'locked_plan_ids';
  static const _planMetaKey = 'plan_visual_meta';

  Future<Set<String>> getLockedPlanIds() async {
    final raw = await _db.getSetting(_lockedPlansKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => e.toString()).toSet();
    } catch (_) {
      return {};
    }
  }

  Future<bool> isPlanLocked(String planId) async {
    final ids = await getLockedPlanIds();
    return ids.contains(planId);
  }

  Future<void> setPlanLocked(String planId, bool locked) async {
    final ids = await getLockedPlanIds();
    if (locked) {
      ids.add(planId);
    } else {
      ids.remove(planId);
    }
    await _db.setSetting(_lockedPlansKey, jsonEncode(ids.toList()));
  }

  Future<Map<String, ({String icon, int color})>> getPlanVisualMeta() async {
    final raw = await _db.getSetting(_planMetaKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) {
        final m = v as Map<String, dynamic>;
        return MapEntry(
          k,
          (
            icon: (m['icon'] as String?) ?? 'savings',
            color: (m['color'] as int?) ?? 0xFF059669,
          ),
        );
      });
    } catch (_) {
      return {};
    }
  }

  Future<void> setPlanVisualMeta(
    String planId, {
    required String icon,
    required int color,
  }) async {
    final meta = await getPlanVisualMeta();
    meta[planId] = (icon: icon, color: color);
    final encoded = {
      for (final e in meta.entries)
        e.key: {'icon': e.value.icon, 'color': e.value.color},
    };
    await _db.setSetting(_planMetaKey, jsonEncode(encoded));
  }

  Future<void> cancelPlan(String planId) async {
    final plan = await _db.getPlanById(planId);
    if (plan == null) throw Exception('Rencana tidak ditemukan');
    if (plan.status == PlanStatus.completed) {
      throw Exception('Rencana yang sudah selesai tidak dapat dibatalkan');
    }

    await _db.transaction(() async {
      await _db.deletePlanSourcesForPlan(planId);
      await _db.updatePlan(plan.copyWith(
        currentAmount: 0,
        status: PlanStatus.cancelled,
        completedAt: const Value(null),
      ));
    });
    await setPlanLocked(planId, false);
  }

  Future<String> createPlan({
    required String name,
    required double targetAmount,
    required DateTime deadline,
    String note = '',
    double initialDeposit = 0,
    String? accountId,
  }) async {
    if (name.trim().isEmpty) {
      throw Exception('Nama rencana wajib diisi');
    }
    if (targetAmount <= 0) {
      throw Exception('Target nominal harus lebih dari 0');
    }
    if (initialDeposit < 0) {
      throw Exception('Setoran awal tidak boleh negatif');
    }

    if (initialDeposit > 0) {
      if (accountId == null || accountId.isEmpty) {
        throw Exception('Pilih rekening sumber untuk setoran awal');
      }
      final accountFreeCash = await _balanceCalc.calculateAccountFreeCash(accountId);
      if (initialDeposit > accountFreeCash + 0.001) {
        throw Exception('Saldo bebas di rekening sumber tidak mencukupi untuk setoran awal');
      }
      final freeCash = await _balanceCalc.calculateFreeCash();
      if (initialDeposit > freeCash + 0.001) {
        throw Exception('Uang bebas tidak mencukupi untuk dialokasikan');
      }
    }

    final id = _uuid.v4();
    final now = DateTime.now();
    final status = _computeStatus(
      currentAmount: initialDeposit,
      targetAmount: targetAmount,
      deadline: deadline,
      now: now,
    );

    await _db.transaction(() async {
      await _db.insertPlan(PlanAllocationsCompanion.insert(
        id: id,
        name: name.trim(),
        targetAmount: targetAmount,
        currentAmount: Value(initialDeposit),
        deadline: deadline,
        status: Value(status),
        note: Value(note.trim()),
        createdAt: now,
      ));

      if (initialDeposit > 0 && accountId != null) {
        await _db.insertPlanSource(PlanAllocationSourcesCompanion.insert(
          id: _uuid.v4(),
          planId: id,
          accountId: accountId,
          amount: initialDeposit,
          allocatedAt: now,
        ));
      }
    });

    return id;
  }

  Future<void> updatePlanDetails({
    required String planId,
    required String name,
    required double targetAmount,
    required DateTime deadline,
    String note = '',
  }) async {
    if (name.trim().isEmpty) throw Exception('Nama rencana wajib diisi');
    if (targetAmount <= 0) throw Exception('Target nominal harus lebih dari 0');

    final plan = await _db.getPlanById(planId);
    if (plan == null) throw Exception('Rencana tidak ditemukan');

    final newStatus = (plan.status == PlanStatus.completed ||
            plan.status == PlanStatus.cancelled)
        ? plan.status
        : _computeStatus(
            currentAmount: plan.currentAmount,
            targetAmount: targetAmount,
            deadline: deadline,
            now: DateTime.now(),
          );

    await _db.updatePlan(plan.copyWith(
      name: name.trim(),
      targetAmount: targetAmount,
      deadline: deadline,
      note: note.trim(),
      status: newStatus,
    ));
  }

  Future<void> allocateToPlan({
    required String planId,
    required String accountId,
    required double amount,
  }) async {
    if (amount <= 0) {
      throw Exception('Nominal alokasi harus lebih dari 0');
    }

    final plan = await _db.getPlanById(planId);
    if (plan == null) throw Exception('Rencana tidak ditemukan');
    if (plan.status == PlanStatus.completed || plan.status == PlanStatus.cancelled) {
      throw Exception('Rencana yang sudah selesai/dibatalkan tidak dapat disetor lagi');
    }

    final accountBalance = await _balanceCalc.calculateAccountBalance(accountId);
    if (amount > accountBalance + 0.001) {
      throw Exception('Saldo rekening tidak mencukupi');
    }

    final accountFreeCash = await _balanceCalc.calculateAccountFreeCash(accountId);
    if (amount > accountFreeCash + 0.001) {
      throw Exception('Saldo bebas pada rekening ini tidak mencukupi (sebagian sudah terkunci di rencana lain)');
    }

    final freeCash = await _balanceCalc.calculateFreeCash();
    if (amount > freeCash + 0.001) {
      throw Exception('Uang bebas tidak mencukupi untuk dialokasikan');
    }

    final newCurrent = plan.currentAmount + amount;
    final status = _computeStatus(
      currentAmount: newCurrent,
      targetAmount: plan.targetAmount,
      deadline: plan.deadline,
      now: DateTime.now(),
    );

    await _db.transaction(() async {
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
    });
  }

  Future<void> deallocateFromPlan({
    required String planId,
    required double amount,
    String? preferredAccountId,
  }) async {
    if (amount <= 0) {
      throw Exception('Nominal penarikan harus lebih dari 0');
    }

    final plan = await _db.getPlanById(planId);
    if (plan == null) throw Exception('Rencana tidak ditemukan');
    if (plan.status == PlanStatus.completed || plan.status == PlanStatus.cancelled) {
      throw Exception('Rencana yang sudah selesai/dibatalkan tidak dapat ditarik lagi');
    }
    if (amount > plan.currentAmount + 0.001) {
      throw Exception('Jumlah melebihi dana teralokasi');
    }

    final newCurrent = (plan.currentAmount - amount).clamp(0.0, double.infinity).toDouble();
    final status = _computeStatus(
      currentAmount: newCurrent,
      targetAmount: plan.targetAmount,
      deadline: plan.deadline,
      now: DateTime.now(),
    );

    await _db.transaction(() async {
      await _reducePlanSources(
        planId: planId,
        amountToReduce: amount,
        preferredAccountId: preferredAccountId,
      );

      await _db.updatePlan(plan.copyWith(
        currentAmount: newCurrent,
        status: status,
        completedAt: const Value(null),
      ));
    });
  }

  Future<void> _reducePlanSources({
    required String planId,
    required double amountToReduce,
    String? preferredAccountId,
  }) async {
    final sources = await _db.getPlanSources(planId);
    if (sources.isEmpty) return;

    // Prioritaskan sumber dari preferredAccountId jika dipilih, lalu terbaru (LIFO).
    final ordered = [...sources];
    if (preferredAccountId != null) {
      ordered.sort((a, b) {
        final aMatch = a.accountId == preferredAccountId ? 0 : 1;
        final bMatch = b.accountId == preferredAccountId ? 0 : 1;
        if (aMatch != bMatch) return aMatch.compareTo(bMatch);
        return b.allocatedAt.compareTo(a.allocatedAt);
      });
    }

    double remaining = amountToReduce;
    for (final src in ordered) {
      if (remaining <= 0.001) break;
      if (src.amount <= remaining + 0.001) {
        remaining -= src.amount;
        await _db.deletePlanSource(src.id);
      } else {
        final updated = src.amount - remaining;
        remaining = 0;
        await _db.updatePlanSourceAmount(src.id, updated);
      }
    }
  }

  double? recommendedMonthlySaving(double target, double current, DateTime deadline) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDay = DateTime(deadline.year, deadline.month, deadline.day);
    final daysLeft = targetDay.difference(today).inDays;
    if (daysLeft <= 0) return null;
    final remaining = target - current;
    if (remaining <= 0) return 0;
    final monthsLeft = (daysLeft / 30.0).clamp(1.0, double.infinity);
    return remaining / monthsLeft;
  }

  double? recommendedWeeklySaving(double target, double current, DateTime deadline) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDay = DateTime(deadline.year, deadline.month, deadline.day);
    final daysLeft = targetDay.difference(today).inDays;
    if (daysLeft <= 0) return null;
    final remaining = target - current;
    if (remaining <= 0) return 0;
    final weeksLeft = (daysLeft / 7.0).clamp(1.0, double.infinity);
    return remaining / weeksLeft;
  }

  Future<void> updateOverdueStatuses() async {
    final plans = await _db.getAllPlans();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final plan in plans) {
      if (plan.status == PlanStatus.active &&
          DateTime(plan.deadline.year, plan.deadline.month, plan.deadline.day)
              .isBefore(today) &&
          plan.currentAmount < plan.targetAmount) {
        await _db.updatePlan(plan.copyWith(status: PlanStatus.overdue));
      }
    }
  }

  Future<void> completePlan(String planId, {String? categoryId}) async {
    final plan = await _db.getPlanById(planId);
    if (plan == null) throw Exception('Rencana tidak ditemukan');
    if (plan.status == PlanStatus.completed || plan.status == PlanStatus.cancelled) {
      throw Exception('Rencana sudah diselesaikan atau dibatalkan');
    }
    if (plan.currentAmount < plan.targetAmount) {
      throw Exception('Rencana belum mencapai target penuh');
    }
    if (plan.currentAmount <= 0) {
      throw Exception('Tidak ada dana teralokasi untuk dicairkan');
    }

    final sources = await _db.getPlanSources(planId);
    if (sources.isEmpty) {
      throw Exception('Tidak ada sumber dana untuk dicairkan');
    }

    final resolvedCategoryId = categoryId ??
        (await _db.getCategoryByName('Lainnya', type: CategoryTypes.expense))?.id;

    await _db.transaction(() async {
      // Agregasikan per rekening dan batasi ketat sebesar plan.currentAmount
      // agar kebal terhadap sisa data legacy sebelum perbaikan.
      final byAccount = <String, double>{};
      double remainingToDisburse = plan.currentAmount;

      for (final source in sources) {
        if (remainingToDisburse <= 0.001) break;
        final take = source.amount <= remainingToDisburse
            ? source.amount
            : remainingToDisburse;
        byAccount[source.accountId] = (byAccount[source.accountId] ?? 0) + take;
        remainingToDisburse -= take;
      }

      final now = DateTime.now();
      for (final entry in byAccount.entries) {
        if (entry.value <= 0) continue;
        await _transactionService.recordTransaction(
          TransactionsCompanion.insert(
            id: _uuid.v4(),
            type: TransactionTypes.expense,
            amount: entry.value,
            accountId: entry.key,
            categoryId: Value(resolvedCategoryId),
            planId: Value(plan.id),
            date: now,
            note: Value('Pencairan rencana: ${plan.name}'),
            createdAt: now,
          ),
        );
      }

      await _db.deletePlanSourcesForPlan(planId);
      await _db.updatePlan(plan.copyWith(
        currentAmount: 0,
        status: PlanStatus.completed,
        completedAt: Value(now),
      ));
    });
  }

  String _computeStatus({
    required double currentAmount,
    required double targetAmount,
    required DateTime deadline,
    required DateTime now,
  }) {
    if (currentAmount >= targetAmount) return PlanStatus.funded;
    final today = DateTime(now.year, now.month, now.day);
    final targetDay = DateTime(deadline.year, deadline.month, deadline.day);
    if (targetDay.isBefore(today)) return PlanStatus.overdue;
    return PlanStatus.active;
  }
}
