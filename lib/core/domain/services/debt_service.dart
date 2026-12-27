import 'dart:convert';

import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/transaction_service.dart';
import 'package:uuid/uuid.dart';

class DebtTypes {
  static const String receivable = 'receivable'; // Piutang (orang berhutang ke kita)
  static const String payable = 'payable'; // Hutang (kita berhutang ke orang)

  static String label(String type) =>
      type == receivable ? 'Piutang' : 'Hutang';
}

class DebtRecord {
  const DebtRecord({
    required this.id,
    required this.personName,
    required this.type,
    required this.totalAmount,
    required this.paidAmount,
    required this.createdAt,
    required this.isSettled,
    this.dueDate,
    this.note = '',
    this.accountId,
    this.accountName,
  });

  final String id;
  final String personName;
  final String type;
  final double totalAmount;
  final double paidAmount;
  final DateTime? dueDate;
  final String note;
  final DateTime createdAt;
  final bool isSettled;
  final String? accountId;
  final String? accountName;

  double get remainingAmount =>
      (totalAmount - paidAmount).clamp(0.0, double.infinity).toDouble();

  double get progress =>
      totalAmount > 0 ? (paidAmount / totalAmount).clamp(0.0, 1.0).toDouble() : 1.0;

  DebtRecord copyWith({
    String? personName,
    String? type,
    double? totalAmount,
    double? paidAmount,
    DateTime? dueDate,
    bool clearDueDate = false,
    String? note,
    bool? isSettled,
    String? accountId,
    String? accountName,
    bool clearAccount = false,
  }) {
    return DebtRecord(
      id: id,
      personName: personName ?? this.personName,
      type: type ?? this.type,
      totalAmount: totalAmount ?? this.totalAmount,
      paidAmount: paidAmount ?? this.paidAmount,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      note: note ?? this.note,
      createdAt: createdAt,
      isSettled: isSettled ?? this.isSettled,
      accountId: clearAccount ? null : (accountId ?? this.accountId),
      accountName: clearAccount ? null : (accountName ?? this.accountName),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'personName': personName,
        'type': type,
        'totalAmount': totalAmount,
        'paidAmount': paidAmount,
        'dueDate': dueDate?.toIso8601String(),
        'note': note,
        'createdAt': createdAt.toIso8601String(),
        'isSettled': isSettled,
        'accountId': accountId,
        'accountName': accountName,
      };

  static DebtRecord fromJson(Map<String, dynamic> json) => DebtRecord(
        id: json['id'] as String,
        personName: json['personName'] as String,
        type: json['type'] as String? ?? DebtTypes.receivable,
        totalAmount: (json['totalAmount'] as num).toDouble(),
        paidAmount: (json['paidAmount'] as num? ?? 0).toDouble(),
        dueDate: json['dueDate'] != null ? DateTime.tryParse(json['dueDate'] as String) : null,
        note: json['note'] as String? ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
        isSettled: json['isSettled'] as bool? ?? false,
        accountId: json['accountId'] as String?,
        accountName: json['accountName'] as String?,
      );
}

class DebtSummary {
  const DebtSummary({
    required this.totalReceivableRemaining,
    required this.totalPayableRemaining,
    required this.activeCount,
    required this.settledCount,
  });

  final double totalReceivableRemaining;
  final double totalPayableRemaining;
  final int activeCount;
  final int settledCount;
}

class DebtService {
  DebtService(this._db, this._txService);

  final AppDatabase _db;
  final TransactionService _txService;
  static const _uuid = Uuid();
  static const _settingKey = 'debts_records_v1';

  Future<List<DebtRecord>> getAllDebts() async {
    final raw = await _db.getSetting(_settingKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final records = list
          .map((e) => DebtRecord.fromJson(e as Map<String, dynamic>))
          .toList();
      records.sort((a, b) {
        if (a.isSettled != b.isSettled) return a.isSettled ? 1 : -1;
        return b.createdAt.compareTo(a.createdAt);
      });
      return records;
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveAll(List<DebtRecord> records) async {
    final encoded = jsonEncode(records.map((e) => e.toJson()).toList());
    await _db.setSetting(_settingKey, encoded);
  }

  Future<String> addDebt({
    required String personName,
    required String type,
    required double totalAmount,
    DateTime? dueDate,
    String note = '',
    String? accountId,
    bool recordInitialTransaction = false,
  }) async {
    final trimmed = personName.trim();
    if (trimmed.isEmpty) throw Exception('Nama pihak wajib diisi.');
    if (totalAmount <= 0) throw Exception('Nominal harus lebih dari 0.');

    final normalizedType =
        type == DebtTypes.payable ? DebtTypes.payable : DebtTypes.receivable;

    String? resolvedAccName;
    if (accountId != null && accountId.isNotEmpty) {
      final acc = await _db.getAccountById(accountId);
      resolvedAccName = acc?.name;

      if (recordInitialTransaction && acc != null) {
        if (normalizedType == DebtTypes.receivable) {
          // Anda meminjamkan / menalangi dari dompet ini -> uang keluar dari dompet
          final expCats = await _db.getCategoriesByType(CategoryTypes.expense);
          final cat = expCats
                  .where((c) =>
                      c.name.toLowerCase().contains('lain') ||
                      c.name.toLowerCase().contains('tagihan'))
                  .firstOrNull ??
              (expCats.isNotEmpty ? expCats.first : null);
          if (cat != null) {
            await _txService.addExpense(
              accountId: accountId,
              amount: totalAmount,
              categoryId: cat.id,
              date: DateTime.now(),
              note: note.trim().isNotEmpty
                  ? 'Piutang ($trimmed): ${note.trim()}'
                  : 'Piutang / Talangan ke $trimmed',
            );
          }
        } else {
          // Anda meminjam uang dan masuk ke dompet ini -> uang masuk ke dompet
          final incCats = await _db.getCategoriesByType(CategoryTypes.income);
          final cat = incCats
                  .where((c) => c.name.toLowerCase().contains('lain'))
                  .firstOrNull ??
              (incCats.isNotEmpty ? incCats.first : null);
          if (cat != null) {
            await _txService.addIncome(
              accountId: accountId,
              amount: totalAmount,
              categoryId: cat.id,
              date: DateTime.now(),
              note: note.trim().isNotEmpty
                  ? 'Hutang ($trimmed): ${note.trim()}'
                  : 'Terima hutang dari $trimmed',
            );
          }
        }
      }
    }

    final all = await getAllDebts();
    final id = _uuid.v4();
    all.add(DebtRecord(
      id: id,
      personName: trimmed,
      type: normalizedType,
      totalAmount: totalAmount,
      paidAmount: 0,
      dueDate: dueDate,
      note: note.trim(),
      createdAt: DateTime.now(),
      isSettled: false,
      accountId: accountId,
      accountName: resolvedAccName,
    ));
    await _saveAll(all);
    return id;
  }

  Future<void> updateDebt({
    required String debtId,
    required String personName,
    required String type,
    required double totalAmount,
    DateTime? dueDate,
    bool clearDueDate = false,
    String note = '',
    String? accountId,
    bool clearAccount = false,
  }) async {
    final trimmed = personName.trim();
    if (trimmed.isEmpty) throw Exception('Nama pihak wajib diisi.');
    if (totalAmount <= 0) throw Exception('Nominal harus lebih dari 0.');

    final all = await getAllDebts();
    final idx = all.indexWhere((d) => d.id == debtId);
    if (idx < 0) throw Exception('Catatan hutang/piutang tidak ditemukan.');

    final existing = all[idx];
    if (totalAmount < existing.paidAmount - 0.01) {
      throw Exception('Total nominal tidak boleh lebih kecil dari jumlah yang sudah terbayar.');
    }

    String? accName;
    if (!clearAccount && accountId != null && accountId.isNotEmpty) {
      final acc = await _db.getAccountById(accountId);
      accName = acc?.name ?? existing.accountName;
    }

    final settled = existing.paidAmount >= totalAmount - 0.01;
    all[idx] = existing.copyWith(
      personName: trimmed,
      type: type == DebtTypes.payable ? DebtTypes.payable : DebtTypes.receivable,
      totalAmount: totalAmount,
      dueDate: dueDate,
      clearDueDate: clearDueDate,
      note: note.trim(),
      isSettled: settled,
      accountId: clearAccount ? null : accountId,
      accountName: clearAccount ? null : accName,
      clearAccount: clearAccount,
    );
    await _saveAll(all);
  }

  Future<void> recordPayment({
    required String debtId,
    required double amount,
    String? accountId,
    bool recordInTransactions = true,
  }) async {
    if (amount <= 0) throw Exception('Nominal pembayaran harus lebih dari 0.');
    final all = await getAllDebts();
    final idx = all.indexWhere((d) => d.id == debtId);
    if (idx < 0) throw Exception('Catatan hutang/piutang tidak ditemukan.');

    final current = all[idx];
    if (current.isSettled) throw Exception('Catatan ini sudah lunas.');
    final effectiveAmount =
        amount > current.remainingAmount ? current.remainingAmount : amount;

    if (recordInTransactions && accountId != null && accountId.isNotEmpty) {
      if (current.type == DebtTypes.receivable) {
        final incCats = await _db.getCategoriesByType(CategoryTypes.income);
        final cat = incCats
                .where((c) => c.name.toLowerCase().contains('lain'))
                .firstOrNull ??
            (incCats.isNotEmpty ? incCats.first : null);
        if (cat != null) {
          await _txService.addIncome(
            accountId: accountId,
            amount: effectiveAmount,
            categoryId: cat.id,
            date: DateTime.now(),
            note: 'Pelunasan piutang: ${current.personName}',
          );
        }
      } else {
        final expCats = await _db.getCategoriesByType(CategoryTypes.expense);
        final cat = expCats
                .where((c) =>
                    c.name.toLowerCase().contains('cicilan') ||
                    c.name.toLowerCase().contains('utang') ||
                    c.name.toLowerCase().contains('tagihan') ||
                    c.name.toLowerCase().contains('lain'))
                .firstOrNull ??
            (expCats.isNotEmpty ? expCats.first : null);
        if (cat != null) {
          await _txService.addExpense(
            accountId: accountId,
            amount: effectiveAmount,
            categoryId: cat.id,
            date: DateTime.now(),
            note: 'Bayar hutang: ${current.personName}',
          );
        }
      }
    }

    final nextPaid = current.paidAmount + effectiveAmount;
    final settled = nextPaid >= current.totalAmount - 0.01;
    all[idx] = current.copyWith(
      paidAmount: settled ? current.totalAmount : nextPaid,
      isSettled: settled,
    );
    await _saveAll(all);
  }

  Future<void> deleteDebt(String debtId) async {
    final all = await getAllDebts();
    all.removeWhere((d) => d.id == debtId);
    await _saveAll(all);
  }

  Future<DebtSummary> getSummary() async {
    final all = await getAllDebts();
    double recv = 0;
    double pay = 0;
    int active = 0;
    int settled = 0;
    for (final d in all) {
      if (d.isSettled) {
        settled++;
      } else {
        active++;
        if (d.type == DebtTypes.receivable) {
          recv += d.remainingAmount;
        } else {
          pay += d.remainingAmount;
        }
      }
    }
    return DebtSummary(
      totalReceivableRemaining: recv,
      totalPayableRemaining: pay,
      activeCount: active,
      settledCount: settled,
    );
  }
}
