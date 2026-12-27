import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showDeleteVerificationModal(BuildContext context, WidgetRef ref, Transaction tx) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _DeleteModal(transaction: tx),
  );
}

class _DeleteModal extends ConsumerStatefulWidget {
  const _DeleteModal({required this.transaction});
  final Transaction transaction;

  @override
  ConsumerState<_DeleteModal> createState() => _DeleteModalState();
}

class _DeleteModalState extends ConsumerState<_DeleteModal> {
  int _step = 1;
  final _pinCtrl = TextEditingController();
  final _hapusCtrl = TextEditingController();
  String? _error;
  bool _verifying = false;
  late final Future<_DelData> _dataFuture;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    _hapusCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppTheme.surfaceCard(context);
    final border = AppTheme.borderColor(context);

    return FutureBuilder<_DelData>(
      future: _dataFuture,
      builder: (context, snap) {
        if (!snap.hasData) {
          return Container(
            height: 200,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            ),
            child: const Center(child: CircularProgressIndicator()),
          );
        }
        final d = snap.data!;
        return Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border(top: BorderSide(color: border)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                children: [
                  Align(
                    child: Container(
                      margin: const EdgeInsets.only(top: 10),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: AppTheme.roseBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFFECDD3)),
                          ),
                          child: const Icon(Icons.shield_outlined, size: 16, color: AppTheme.rose),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Verifikasi 2 Langkah Hapus Transaksi',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                'Langkah $_step dari 2 • Proteksi Keamanan FinTrack',
                                style: const TextStyle(fontSize: 10, color: AppTheme.textSlate500),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close, size: 18),
                          tooltip: 'Tutup',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Divider(height: 1, color: border),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(
                    left: 16,
                    right: 16,
                    top: 16,
                    bottom: MediaQuery.of(context).viewInsets.bottom + 16,
                  ),
                  child: _step == 1 ? _step1(context, d) : _step2(context, d),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _step1(BuildContext context, _DelData d) {
    final tx = widget.transaction;
    final isIncome = tx.type == TransactionTypes.income;
    final isExpense = tx.type == TransactionTypes.expense;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFFDE68A)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xFFD97706)),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Apakah Anda yakin ingin menghapus transaksi ini?',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF92400E)),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Penghapusan ini akan membatalkan mutasi dan mengembalikan saldo rekening ke posisi sebelum transaksi dicatat.',
                      style: TextStyle(fontSize: 11, color: Color(0xFFB45309), height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.scaffoldBg(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderColor(context)),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Tipe Mutasi', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: isIncome
                          ? AppTheme.emeraldBg
                          : isExpense
                              ? AppTheme.roseBg
                              : AppTheme.royalBlueSoftBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      TransactionTypes.label(tx.type),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: isIncome
                            ? AppTheme.emeraldText
                            : isExpense
                                ? AppTheme.roseText
                                : AppTheme.royalBlue,
                      ),
                    ),
                  ),
                ],
              ),
              Divider(height: 16, color: AppTheme.borderColor(context)),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Nominal', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500)),
                  Text(
                    formatCurrency(tx.amount),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 15, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Rekening', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500)),
                  Text(d.accountName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ],
              ),
              if (tx.note.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Catatan', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500)),
                    Expanded(
                      child: Text(
                        tx.note,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                        textAlign: TextAlign.right,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Tanggal', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500)),
                  Text(
                    date_util.formatDate(tx.date),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: AppTheme.textSlate600),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.royalBlueSoftBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.royalBlueSoftBorder),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.refresh, size: 16, color: AppTheme.royalBlue),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Restorasi Saldo Otomatis:',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF1E40AF)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      d.restorationMsg,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF1D4ED8), height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Batal', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => setState(() => _step = 2),
                icon: const Icon(Icons.arrow_forward, size: 14),
                label: const Text('Lanjut Verifikasi', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.royalBlue,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _step2(BuildContext context, _DelData d) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.roseBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFFECDD3)),
          ),
          child: Row(
            children: [
              const Icon(Icons.lock_outline, size: 18, color: AppTheme.rose),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Verifikasi Keamanan Diperlukan',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF9F1239)),
                    ),
                    Text(
                      d.isPinEnabled
                          ? 'Masukkan 4 digit PIN keamanan Anda untuk menyetujui penghapusan.'
                          : 'Ketik "HAPUS" untuk mengonfirmasi tindakan permanen ini.',
                      style: const TextStyle(fontSize: 11, color: Color(0xFFBE123C), height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (d.isPinEnabled) ...[
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.key, size: 14, color: AppTheme.royalBlue),
              SizedBox(width: 6),
              Text('Masukkan PIN FinTrack', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pinCtrl,
            obscureText: true,
            maxLength: 4,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 22,
              fontWeight: FontWeight.w900,
              letterSpacing: 8,
            ),
            decoration: InputDecoration(
              hintText: '••••',
              counterText: '',
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
        ] else ...[
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('Ketik HAPUS pada kotak di bawah:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _hapusCtrl,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 2),
            decoration: InputDecoration(
              hintText: 'HAPUS',
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.roseBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFECDD3)),
            ),
            child: Text(
              _error!,
              style: const TextStyle(color: AppTheme.roseText, fontSize: 11, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _verifying ? null : () => setState(() => _step = 1),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Kembali'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: _verifying ? null : () => _verify(d),
                icon: _verifying
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.delete_outline, size: 14),
                label: const Text('Hapus & Pulihkan', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.rose,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _verify(_DelData d) async {
    setState(() => _verifying = true);
    try {
      if (d.isPinEnabled) {
        final valid = await ref.read(securityServiceProvider).verifyPin(_pinCtrl.text.trim());
        if (!valid) {
          if (mounted) {
            setState(() {
              _error = 'PIN verifikasi salah. Silakan periksa kembali.';
              _verifying = false;
            });
          }
          return;
        }
      } else {
        if (_hapusCtrl.text.trim().toUpperCase() != 'HAPUS') {
          if (mounted) {
            setState(() {
              _error = 'Ketik kata "HAPUS" untuk konfirmasi.';
              _verifying = false;
            });
          }
          return;
        }
      }

      await ref.read(transactionServiceProvider).deleteTransaction(widget.transaction);
      invalidateFinancialData(ref);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transaksi dihapus & saldo dipulihkan')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Gagal menghapus transaksi: $e';
          _verifying = false;
        });
      }
    }
  }

  Future<_DelData> _loadData() async {
    final db = ref.read(databaseProvider);
    final sec = ref.read(securityServiceProvider);
    final tx = widget.transaction;
    final acc = await db.getAccountById(tx.accountId);
    final toAcc = tx.toAccountId != null ? await db.getAccountById(tx.toAccountId!) : null;
    final plan = tx.planId != null ? await db.getPlanById(tx.planId!) : null;
    final isPinEnabled = await sec.isPinSet();

    final accName = acc?.name ?? 'Rekening';
    String restoration;
    if (tx.type == TransactionTypes.expense) {
      restoration = 'Saldo $accName akan bertambah kembali sebesar ${formatCurrency(tx.amount)}.';
      if (plan != null) {
        restoration += ' Dana rencana "${plan.name}" juga akan dikembalikan sebesar ${formatCurrency(tx.amount)}.';
      }
    } else if (tx.type == TransactionTypes.income) {
      restoration = 'Saldo $accName akan dikurangi kembali sebesar ${formatCurrency(tx.amount)}.';
    } else if (tx.type == TransactionTypes.transfer) {
      final totalBack = tx.amount + tx.feeAmount;
      final feeInfo = tx.feeAmount > 0 ? ' (termasuk biaya admin ${formatCurrency(tx.feeAmount)})' : '';
      restoration =
          'Saldo $accName dikembalikan +${formatCurrency(totalBack)}$feeInfo dan saldo ${toAcc?.name ?? 'Rekening Tujuan'} dikurangi -${formatCurrency(tx.amount)}.';
    } else {
      final sign = tx.amount >= 0 ? 'dikurangi' : 'ditambah';
      restoration =
          'Koreksi saldo pada $accName akan dibatalkan ($sign ${formatCurrency(tx.amount.abs())}).';
    }

    return _DelData(
      accountName: accName,
      isPinEnabled: isPinEnabled,
      restorationMsg: restoration,
    );
  }
}

class _DelData {
  _DelData({
    required this.accountName,
    required this.isPinEnabled,
    required this.restorationMsg,
  });

  final String accountName;
  final bool isPinEnabled;
  final String restorationMsg;
}
