import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
    final secondary = AppTheme.secondaryText(context);

    return FutureBuilder<_DelData>(
      future: _dataFuture,
      builder: (context, snap) {
        if (!snap.hasData) {
          return Container(
            height: 200,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: const Center(child: CircularProgressIndicator()),
          );
        }
        final d = snap.data!;
        return Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.90),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: secondary.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppTheme.rose.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(LucideIcons.shield, size: 18, color: AppTheme.rose),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Hapus Transaksi',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            'Langkah $_step dari 2 • Restorasi Saldo Otomatis',
                            style: TextStyle(fontSize: 11, color: secondary),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(LucideIcons.x, size: 19),
                      tooltip: 'Tutup',
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    16,
                    20,
                    MediaQuery.of(context).viewInsets.bottom +
                        MediaQuery.of(context).padding.bottom +
                        20,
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
    final secondary = AppTheme.secondaryText(context);
    final subtle = AppTheme.subtleFill(context);
    final badgeColor = isIncome
        ? AppTheme.emerald
        : isExpense
            ? AppTheme.rose
            : AppTheme.sky;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.amber.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(LucideIcons.triangleAlert, size: 18, color: AppTheme.amber),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Yakin ingin menghapus transaksi ini?',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      d.restorationMsg,
                      style: TextStyle(fontSize: 11.5, color: secondary, height: 1.4),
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
            color: subtle,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Tipe Mutasi', style: TextStyle(fontSize: 12, color: secondary)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      TransactionTypes.label(tx.type),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Nominal', style: TextStyle(fontSize: 12, color: secondary)),
                  Text(
                    formatCurrency(tx.amount.abs()),
                    style: AppTheme.moneyStyle(context, fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Dompet', style: TextStyle(fontSize: 12, color: secondary)),
                  Text(d.accountName,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ],
              ),
              if (tx.note.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Catatan', style: TextStyle(fontSize: 12, color: secondary)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        tx.note,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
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
                  Text('Tanggal', style: TextStyle(fontSize: 12, color: secondary)),
                  Text(
                    date_util.formatDate(tx.date),
                    style: TextStyle(fontSize: 12, color: secondary, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Batal'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => _step = 2);
                },
                icon: const Icon(LucideIcons.arrowRight, size: 15),
                label: const Text('Lanjut'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _step2(BuildContext context, _DelData d) {
    final secondary = AppTheme.secondaryText(context);

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.rose.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Icon(LucideIcons.lock, size: 18, color: AppTheme.rose),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Verifikasi Keamanan Diperlukan',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.rose,
                      ),
                    ),
                    Text(
                      d.isPinEnabled
                          ? 'Masukkan 4 digit PIN keamanan Anda untuk menyetujui penghapusan.'
                          : 'Ketik "HAPUS" untuk mengonfirmasi tindakan permanen ini.',
                      style: TextStyle(fontSize: 11.5, color: secondary, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (d.isPinEnabled) ...[
          TextField(
            controller: _pinCtrl,
            obscureText: true,
            maxLength: 4,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            style: AppTheme.moneyStyle(
              context,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: 12,
            ),
            decoration: const InputDecoration(
              hintText: '••••',
              counterText: '',
              labelText: 'PIN 4 Digit',
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
        ] else ...[
          TextField(
            controller: _hapusCtrl,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 2),
            decoration: const InputDecoration(
              labelText: 'Ketik HAPUS untuk konfirmasi',
              hintText: 'HAPUS',
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            style: const TextStyle(
              color: AppTheme.rose,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _verifying ? null : () => setState(() => _step = 1),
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
                    : const Icon(LucideIcons.trash2, size: 15),
                label: const Text('Hapus'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.rose,
                  foregroundColor: Colors.white,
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
          HapticFeedback.heavyImpact();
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
      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Transaksi dihapus & saldo dipulihkan'),
            backgroundColor: AppTheme.emerald,
          ),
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

    final accName = acc?.name ?? 'Dompet';
    String restoration;
    if (tx.type == TransactionTypes.expense) {
      restoration = 'Saldo $accName akan kembali bertambah ${formatCurrency(tx.amount)}.';
      if (plan != null) {
        restoration +=
            ' Dana kantong "${plan.name}" juga dikembalikan ${formatCurrency(tx.amount)}.';
      }
    } else if (tx.type == TransactionTypes.income) {
      restoration = 'Saldo $accName akan dikurangi kembali ${formatCurrency(tx.amount)}.';
    } else if (tx.type == TransactionTypes.transfer) {
      final totalBack = tx.amount + tx.feeAmount;
      final feeInfo = tx.feeAmount > 0 ? ' (termasuk admin ${formatCurrency(tx.feeAmount)})' : '';
      restoration =
          'Saldo $accName kembali +${formatCurrency(totalBack)}$feeInfo dan ${toAcc?.name ?? 'Dompet Tujuan'} dikurangi -${formatCurrency(tx.amount)}.';
    } else {
      final sign = tx.amount >= 0 ? 'dikurangi' : 'ditambah';
      restoration =
          'Koreksi saldo pada $accName dibatalkan ($sign ${formatCurrency(tx.amount.abs())}).';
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
