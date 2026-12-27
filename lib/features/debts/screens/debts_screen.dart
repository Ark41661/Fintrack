import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/services/debt_service.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/app_alert.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class DebtsScreen extends ConsumerStatefulWidget {
  const DebtsScreen({super.key});

  @override
  ConsumerState<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends ConsumerState<DebtsScreen> {
  String _filter = 'active'; // active | receivable | payable | settled

  @override
  Widget build(BuildContext context) {
    final debtsAsync = ref.watch(debtsProvider);
    final summary = ref.watch(debtSummaryProvider).valueOrNull;
    final accounts = ref.watch(allAccountsProvider).valueOrNull ?? <Account>[];
    final accountsById = {for (final a in accounts) a.id: a};
    final visible = ref.watch(balanceVisibleProvider);
    final secondary = AppTheme.secondaryText(context);

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        title: const Text('Hutang & Piutang'),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/split-bill'),
            icon: const Icon(LucideIcons.users, size: 16),
            label: const Text('Patungan', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          IconButton(
            icon: const Icon(LucideIcons.plus, size: 21),
            tooltip: 'Catat baru',
            onPressed: () => _openDebtFormModal(context),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          HapticFeedback.lightImpact();
          invalidateFinancialData(ref);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            // Summary Banner
            Row(
              children: [
                Expanded(
                  child: ObsidianCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(LucideIcons.arrowDownLeft,
                                size: 15, color: AppTheme.emerald),
                            const SizedBox(width: 6),
                            Text(
                              'Piutang (Akan Masuk)',
                              style: TextStyle(
                                fontSize: 11,
                                color: secondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          visible
                              ? formatCompactCurrency(
                                  summary?.totalReceivableRemaining ?? 0)
                              : '••••',
                          style: AppTheme.moneyStyle(
                            context,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.emerald,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ObsidianCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(LucideIcons.arrowUpRight,
                                size: 15, color: AppTheme.rose),
                            const SizedBox(width: 6),
                            Text(
                              'Hutang (Harus Bayar)',
                              style: TextStyle(
                                fontSize: 11,
                                color: secondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          visible
                              ? formatCompactCurrency(
                                  summary?.totalPayableRemaining ?? 0)
                              : '••••',
                          style: AppTheme.moneyStyle(
                            context,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.rose,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            PillSegmentedBar<String>(
              items: const [
                (value: 'active', label: 'Aktif'),
                (value: DebtTypes.receivable, label: 'Piutang'),
                (value: DebtTypes.payable, label: 'Hutang'),
                (value: 'settled', label: 'Lunas'),
              ],
              selected: _filter,
              onSelect: (v) => setState(() => _filter = v),
            ),
            const SizedBox(height: 14),
            debtsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (debts) {
                final filtered = debts.where((d) {
                  return switch (_filter) {
                    'active' => !d.isSettled,
                    'settled' => d.isSettled,
                    DebtTypes.receivable =>
                      !d.isSettled && d.type == DebtTypes.receivable,
                    DebtTypes.payable =>
                      !d.isSettled && d.type == DebtTypes.payable,
                    _ => true,
                  };
                }).toList();

                if (filtered.isEmpty) {
                  return EmptyState(
                    icon: LucideIcons.handCoins,
                    message: _filter == 'settled'
                        ? 'Belum ada catatan yang lunas.'
                        : 'Belum ada catatan hutang/piutang.\nCatat talangan agar tidak lupa menagih atau membayar.',
                    action: FilledButton.icon(
                      onPressed: () => _openDebtFormModal(context),
                      icon: const Icon(LucideIcons.plus, size: 17),
                      label: const Text('Catat Sekarang'),
                    ),
                  );
                }

                return Column(
                  children: filtered.map((d) {
                    final resolvedWalletName =
                        (d.accountId != null ? accountsById[d.accountId]?.name : null) ??
                            d.accountName;
                    return _DebtCard(
                      record: d,
                      walletName: resolvedWalletName,
                      visible: visible,
                      onEdit: () => _openDebtFormModal(context, existing: d),
                      onPay: () => _openPaymentModal(context, d),
                      onDelete: () => _deleteDebt(d),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openDebtFormModal(context),
        backgroundColor: AppTheme.accentPrimary(context),
        foregroundColor: AppTheme.accentOnPrimary(context),
        icon: const Icon(LucideIcons.plus, size: 19),
        label: const Text('Catat Baru', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }

  Future<void> _deleteDebt(DebtRecord d) async {
    final ok = await showConfirmAlert(
      context,
      title: 'Hapus Catatan?',
      message: 'Catatan ${DebtTypes.label(d.type)} dengan "${d.personName}" akan dihapus.',
      confirmText: 'Hapus',
      confirmColor: AppTheme.rose,
    );
    if (!ok) return;
    await ref.read(debtServiceProvider).deleteDebt(d.id);
    HapticFeedback.lightImpact();
    invalidateFinancialData(ref);
  }

  /// Modal Tambah & Edit Hutang/Piutang lengkap dengan pemilihan Dompet Sumber/Tujuan.
  Future<void> _openDebtFormModal(BuildContext context, {DebtRecord? existing}) async {
    final isEdit = existing != null;
    final accs = ref.read(accountsProvider).valueOrNull ?? <Account>[];
    final balancesMap = ref.read(accountBalancesProvider).valueOrNull ?? {};

    final nameCtrl = TextEditingController(text: existing?.personName ?? '');
    final amtCtrl = TextEditingController(
      text: isEdit ? formatRupiahNoSymbol(existing.totalAmount) : '',
    );
    final noteCtrl = TextEditingController(text: existing?.note ?? '');

    var type = existing?.type ?? DebtTypes.receivable;
    DateTime? dueDate = existing?.dueDate;
    String? selectedAccId = existing?.accountId ?? (accs.isNotEmpty ? accs.first.id : null);
    // Saat buat baru: default catat mutasi dompet aktif untuk Piutang (talangan keluar dari dompet)
    var recordInitialTx = !isEdit && accs.isNotEmpty && type == DebtTypes.receivable;

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) {
            final isReceivable = type == DebtTypes.receivable;
            final secondary = AppTheme.secondaryText(ctx);

            return Container(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.90),
              decoration: BoxDecoration(
                color: AppTheme.surfaceCard(ctx),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 14,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: secondary.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: (isReceivable ? AppTheme.emerald : AppTheme.rose)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            isEdit ? LucideIcons.pencil : LucideIcons.handCoins,
                            size: 18,
                            color: isReceivable ? AppTheme.emerald : AppTheme.rose,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isEdit ? 'Edit Hutang / Piutang' : 'Catat Hutang / Piutang',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(LucideIcons.x, size: 19),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    PillSegmentedBar<String>(
                      items: const [
                        (value: DebtTypes.receivable, label: 'Piutang (Orang Utang)'),
                        (value: DebtTypes.payable, label: 'Hutang (Saya Utang)'),
                      ],
                      selected: type,
                      onSelect: (v) => setModalState(() {
                        type = v;
                        if (!isEdit && accs.isNotEmpty) {
                          recordInitialTx = v == DebtTypes.receivable;
                        }
                      }),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nama Orang / Pihak *',
                        hintText: 'Contoh: Budi, Rina, Warung...',
                        prefixIcon: Icon(LucideIcons.user, size: 17),
                      ),
                    ),
                    const SizedBox(height: 12),
                    BigAmountField(controller: amtCtrl),
                    if (isEdit && existing.paidAmount > 0) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Sudah terbayar: ${formatCurrency(existing.paidAmount)} (total minimal sebesar ini)',
                        style: TextStyle(fontSize: 11, color: secondary),
                      ),
                    ],
                    if (accs.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        isReceivable
                            ? 'Dari Dompet Mana? (Sumber Dana Talangan)'
                            : 'Terkait Dompet (Opsional)',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 64,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: accs.length + 1,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, idx) {
                            if (idx == 0) {
                              final sel = selectedAccId == null;
                              return InkWell(
                                onTap: () => setModalState(() {
                                  selectedAccId = null;
                                  recordInitialTx = false;
                                }),
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: sel
                                        ? AppTheme.accentPrimary(ctx)
                                        : AppTheme.subtleFill(ctx),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        'Tanpa Dompet',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: sel
                                              ? AppTheme.accentOnPrimary(ctx)
                                              : AppTheme.primaryText(ctx),
                                        ),
                                      ),
                                      Text(
                                        'Catatan saja',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: sel
                                              ? AppTheme.accentOnPrimary(ctx).withValues(alpha: 0.8)
                                              : secondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }
                            final acc = accs[idx - 1];
                            final sel = selectedAccId == acc.id;
                            final bal = balancesMap[acc.id] ?? acc.initialBalance;
                            final col = Color(acc.color);
                            return InkWell(
                              onTap: () => setModalState(() => selectedAccId = acc.id),
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: sel ? col : AppTheme.subtleFill(ctx),
                                  borderRadius: BorderRadius.circular(14),
                                  border: sel
                                      ? null
                                      : Border.all(color: col.withValues(alpha: 0.25)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          LucideIcons.wallet,
                                          size: 13,
                                          color: sel ? Colors.white : col,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          acc.name,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: sel ? Colors.white : AppTheme.primaryText(ctx),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      formatCompactCurrency(bal),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: sel
                                            ? Colors.white.withValues(alpha: 0.85)
                                            : secondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      if (!isEdit && selectedAccId != null) ...[
                        const SizedBox(height: 6),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            isReceivable
                                ? 'Potong saldo dompet ini sekarang'
                                : 'Tambahkan ke saldo dompet ini sekarang',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            isReceivable
                                ? 'Mencatat pengeluaran talangan di riwayat dompet'
                                : 'Aktifkan jika uang pinjaman benar-benar masuk ke dompet',
                            style: const TextStyle(fontSize: 11),
                          ),
                          value: recordInitialTx,
                          activeThumbColor: AppTheme.emerald,
                          onChanged: (v) => setModalState(() => recordInitialTx = v),
                        ),
                      ],
                    ],
                    const SizedBox(height: 10),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate:
                              dueDate ?? DateTime.now().add(const Duration(days: 14)),
                          firstDate: DateTime.now().subtract(const Duration(days: 365)),
                          lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
                        );
                        if (picked != null) setModalState(() => dueDate = picked);
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                        decoration: BoxDecoration(
                          color: AppTheme.subtleFill(ctx),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.calendar, size: 16),
                            const SizedBox(width: 10),
                            Text(
                              dueDate == null
                                  ? 'Jatuh Tempo (Opsional)'
                                  : 'Jatuh Tempo: ${date_util.formatDate(dueDate!)}',
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                            const Spacer(),
                            if (dueDate != null)
                              InkWell(
                                onTap: () => setModalState(() => dueDate = null),
                                child: const Icon(LucideIcons.x, size: 15),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Keterangan (Opsional)',
                        hintText: 'Contoh: Talangan makan siang, tiket konser...',
                        prefixIcon: Icon(LucideIcons.fileText, size: 17),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () async {
                          final amt = evaluateAmountExpression(amtCtrl.text);
                          final messenger = ScaffoldMessenger.of(this.context);
                          if (nameCtrl.text.trim().isEmpty || amt <= 0) {
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text('Isi nama dan nominal lebih dari Rp 0'),
                              ),
                            );
                            return;
                          }
                          try {
                            final svc = ref.read(debtServiceProvider);
                            if (isEdit) {
                              await svc.updateDebt(
                                debtId: existing.id,
                                personName: nameCtrl.text.trim(),
                                type: type,
                                totalAmount: amt,
                                dueDate: dueDate,
                                clearDueDate: dueDate == null,
                                note: noteCtrl.text.trim(),
                                accountId: selectedAccId,
                                clearAccount: selectedAccId == null,
                              );
                            } else {
                              await svc.addDebt(
                                personName: nameCtrl.text.trim(),
                                type: type,
                                totalAmount: amt,
                                dueDate: dueDate,
                                note: noteCtrl.text.trim(),
                                accountId: selectedAccId,
                                recordInitialTransaction: recordInitialTx,
                              );
                            }
                            HapticFeedback.mediumImpact();
                            invalidateFinancialData(ref);
                            if (ctx.mounted) Navigator.pop(ctx);
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  isEdit
                                      ? 'Catatan berhasil diperbarui'
                                      : 'Catatan ${DebtTypes.label(type)} berhasil disimpan',
                                ),
                                backgroundColor: AppTheme.emerald,
                              ),
                            );
                          } catch (e) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(e.toString().replaceFirst('Exception: ', '')),
                                backgroundColor: AppTheme.rose,
                              ),
                            );
                          }
                        },
                        icon: const Icon(LucideIcons.check, size: 17),
                        label: Text(isEdit ? 'Simpan Perubahan' : 'Simpan Catatan'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } finally {
      nameCtrl.dispose();
      amtCtrl.dispose();
      noteCtrl.dispose();
    }
  }

  Future<void> _openPaymentModal(BuildContext context, DebtRecord d) async {
    final accs = ref.read(accountsProvider).valueOrNull ?? <Account>[];
    final amtCtrl = TextEditingController(
      text: formatRupiahNoSymbol(d.remainingAmount),
    );
    var recordTx = accs.isNotEmpty;
    String? selectedAccId = (d.accountId != null && accs.any((a) => a.id == d.accountId))
        ? d.accountId
        : (accs.isNotEmpty ? accs.first.id : null);
    final isReceivable = d.type == DebtTypes.receivable;

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => Container(
            decoration: BoxDecoration(
              color: AppTheme.surfaceCard(ctx),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            ),
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.secondaryText(ctx).withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    isReceivable
                        ? 'Terima Pembayaran dari ${d.personName}'
                        : 'Bayar Hutang ke ${d.personName}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Sisa tagihan: ${formatCurrency(d.remainingAmount)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.secondaryText(ctx),
                    ),
                  ),
                  const SizedBox(height: 14),
                  BigAmountField(controller: amtCtrl),
                  const SizedBox(height: 12),
                  if (accs.isNotEmpty) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        isReceivable
                            ? 'Catat sebagai Pemasukan di Dompet'
                            : 'Catat sebagai Pengeluaran di Dompet',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Otomatis memperbarui saldo rekening Anda',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: recordTx,
                      activeThumbColor: AppTheme.emerald,
                      onChanged: (v) => setModalState(() => recordTx = v),
                    ),
                    if (recordTx) ...[
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        key: ValueKey('debt_pay_acc_$selectedAccId'),
                        initialValue: selectedAccId,
                        decoration: InputDecoration(
                          labelText: isReceivable ? 'Masuk ke Dompet' : 'Bayar dari Dompet',
                        ),
                        items: accs
                            .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                            .toList(),
                        onChanged: (v) => setModalState(() => selectedAccId = v),
                      ),
                    ],
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () async {
                        final payAmt = evaluateAmountExpression(amtCtrl.text);
                        if (payAmt <= 0) return;
                        final messenger = ScaffoldMessenger.of(this.context);
                        try {
                          await ref.read(debtServiceProvider).recordPayment(
                                debtId: d.id,
                                amount: payAmt,
                                accountId: recordTx ? selectedAccId : null,
                                recordInTransactions: recordTx,
                              );
                          HapticFeedback.mediumImpact();
                          invalidateFinancialData(ref);
                          if (ctx.mounted) Navigator.pop(ctx);
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                'Pembayaran ${formatCurrency(payAmt)} berhasil dicatat',
                              ),
                              backgroundColor: AppTheme.emerald,
                            ),
                          );
                        } catch (e) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                e.toString().replaceFirst('Exception: ', ''),
                              ),
                              backgroundColor: AppTheme.rose,
                            ),
                          );
                        }
                      },
                      icon: const Icon(LucideIcons.check, size: 17),
                      label: Text(isReceivable ? 'Konfirmasi Terima' : 'Konfirmasi Bayar'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } finally {
      amtCtrl.dispose();
    }
  }
}

class _DebtCard extends StatelessWidget {
  const _DebtCard({
    required this.record,
    required this.visible,
    required this.onEdit,
    required this.onPay,
    required this.onDelete,
    this.walletName,
  });

  final DebtRecord record;
  final String? walletName;
  final bool visible;
  final VoidCallback onEdit;
  final VoidCallback onPay;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isReceivable = record.type == DebtTypes.receivable;
    final col = record.isSettled
        ? AppTheme.emerald
        : (isReceivable ? AppTheme.emerald : AppTheme.rose);
    final secondary = AppTheme.secondaryText(context);

    return ObsidianCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: col.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  record.isSettled
                      ? LucideIcons.circleCheck
                      : (isReceivable
                          ? LucideIcons.arrowDownLeft
                          : LucideIcons.arrowUpRight),
                  size: 19,
                  color: col,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.personName,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${DebtTypes.label(record.type)}${walletName != null ? ' • $walletName' : ''}${record.dueDate != null ? ' • ${date_util.formatDate(record.dueDate!)}' : ''}',
                      style: TextStyle(fontSize: 11, color: secondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    visible
                        ? formatCurrency(
                            record.isSettled ? record.totalAmount : record.remainingAmount)
                        : '••••••',
                    style: AppTheme.moneyStyle(
                      context,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: col,
                    ),
                  ),
                  Text(
                    record.isSettled ? 'Lunas ✓' : 'Sisa',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: record.isSettled ? AppTheme.emerald : secondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (record.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              record.note,
              style: TextStyle(fontSize: 12, color: secondary),
            ),
          ],
          if (!record.isSettled) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: record.progress,
                minHeight: 6,
                backgroundColor: AppTheme.subtleFill(context),
                valueColor: AlwaysStoppedAnimation(col),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Terbayar: ${visible ? formatCompactCurrency(record.paidAmount) : '••••'} / ${visible ? formatCompactCurrency(record.totalAmount) : '••••'}',
                    style: TextStyle(fontSize: 11, color: secondary),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  onPressed: onEdit,
                  icon: Icon(LucideIcons.pencil, size: 16, color: secondary),
                  tooltip: 'Edit catatan',
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  onPressed: onDelete,
                  icon: Icon(LucideIcons.trash2, size: 16, color: secondary),
                  tooltip: 'Hapus',
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 4),
                FilledButton(
                  onPressed: onPay,
                  style: FilledButton.styleFrom(
                    backgroundColor: col,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    minimumSize: Size.zero,
                  ),
                  child: Text(
                    isReceivable ? 'Terima' : 'Bayar',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(LucideIcons.pencil, size: 13),
                  label: const Text('Edit', style: TextStyle(fontSize: 11)),
                  style: TextButton.styleFrom(
                    foregroundColor: secondary,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                  ),
                ),
                TextButton.icon(
                  onPressed: onDelete,
                  icon: const Icon(LucideIcons.trash2, size: 13),
                  label: const Text('Hapus', style: TextStyle(fontSize: 11)),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.rose,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
