import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/app_alert.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:fintrack/features/accounts/widgets/account_modal.dart';
import 'package:fintrack/features/accounts/widgets/quick_reconcile_modal.dart';
import 'package:fintrack/features/transactions/widgets/transaction_detail_modal.dart';
import 'package:fintrack/features/transactions/widgets/transfer_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class AccountDetailScreen extends ConsumerWidget {
  const AccountDetailScreen({super.key, required this.accountId});

  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(allAccountsProvider);
    final balancesMap = ref.watch(accountBalancesProvider).valueOrNull ?? {};
    final lockedMap = ref.watch(accountLockedAmountsProvider).valueOrNull ?? {};
    final allTxs = ref.watch(transactionsProvider).valueOrNull ?? <Transaction>[];
    final secondary = AppTheme.secondaryText(context);

    return accountsAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('Error: $e'))),
      data: (accounts) {
        final account = accounts.where((a) => a.id == accountId).firstOrNull;
        if (account == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Dompet')),
            body: const Center(child: Text('Dompet tidak ditemukan')),
          );
        }

        final balance = balancesMap[account.id] ?? account.initialBalance;
        final locked = lockedMap[account.id] ?? 0;
        final free = (balance - locked).clamp(0.0, double.infinity).toDouble();
        final txs = allTxs
            .where((t) => t.accountId == account.id || t.toAccountId == account.id)
            .toList();

        final baseColor = Color(account.color);
        final hsl = HSLColor.fromColor(baseColor);
        final deeper = hsl.withLightness((hsl.lightness * 0.50).clamp(0.10, 0.35)).toColor();
        final mid = hsl.withLightness((hsl.lightness * 0.68).clamp(0.16, 0.45)).toColor();

        return Scaffold(
          backgroundColor: AppTheme.scaffoldBg(context),
          appBar: AppBar(
            title: Text(account.name),
            actions: [
              IconButton(
                icon: const Icon(LucideIcons.pencil, size: 19),
                tooltip: 'Edit dompet',
                onPressed: () => showAccountModal(context, ref, accountId: account.id),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
            children: [
              // Obsidian Gradient Hero Wallet Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [mid, deeper],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: deeper.withValues(alpha: 0.28),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Icon(LucideIcons.wallet, size: 18, color: Colors.white),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AccountTypes.label(account.type),
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.8),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (account.accountNumber != null &&
                                  account.accountNumber!.isNotEmpty)
                                Text(
                                  account.accountNumber!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Saldo Tercatat',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatCurrency(balance),
                      style: const TextStyle(
                        fontFamily: AppTheme.fontFamily,
                        fontFeatures: [FontFeature.tabularFigures()],
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(height: 1, color: Colors.white.withValues(alpha: 0.14)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bebas Terpakai',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: Colors.white.withValues(alpha: 0.75),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                formatCurrency(free),
                                style: const TextStyle(
                                  fontFamily: AppTheme.fontFamily,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFA7F3D0),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'Terkunci Rencana',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: Colors.white.withValues(alpha: 0.75),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                formatCurrency(locked),
                                style: const TextStyle(
                                  fontFamily: AppTheme.fontFamily,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.amberBright,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        showQuickReconcileModal(
                          context,
                          ref,
                          account: account,
                          currentRecordedBalance: balance,
                        );
                      },
                      icon: const Icon(LucideIcons.calculator, size: 16),
                      label: const Text('Cek Saldo', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          showTransferModal(context, ref, defaultFromId: account.id),
                      icon: const Icon(LucideIcons.arrowLeftRight, size: 16),
                      label: const Text('Transfer', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    onPressed: account.isActive
                        ? () => _archiveAccount(context, ref, account, balance, locked)
                        : null,
                    icon: const Icon(LucideIcons.trash2, size: 17),
                    tooltip: account.isActive ? 'Arsipkan dompet' : 'Diarsipkan',
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SectionHeader(title: 'Riwayat Mutasi (${txs.length})'),
              const SizedBox(height: 10),
              if (txs.isEmpty)
                ObsidianCard(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'Belum ada transaksi di dompet ini',
                      style: TextStyle(fontSize: 12, color: secondary),
                    ),
                  ),
                )
              else
                ObsidianCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (var i = 0; i < txs.length; i++) ...[
                        if (i > 0) const Divider(indent: 16, endIndent: 16),
                        _buildTxTile(context, ref, txs[i], account.id, secondary),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTxTile(
    BuildContext context,
    WidgetRef ref,
    Transaction tx,
    String accId,
    Color secondary,
  ) {
    final isCredit = tx.type == TransactionTypes.income ||
        (tx.type == TransactionTypes.transfer && tx.toAccountId == accId) ||
        (tx.type == TransactionTypes.adjustment && tx.amount > 0);
    return ListTile(
      onTap: () => showTransactionDetailModal(context, ref, tx),
      title: Text(
        tx.note.isNotEmpty ? tx.note : TransactionTypes.label(tx.type),
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        date_util.formatDateTime(tx.date),
        style: TextStyle(fontSize: 11, color: secondary),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${isCredit ? '+' : '-'}${formatCurrency(tx.amount.abs())}',
            style: AppTheme.moneyStyle(
              context,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: isCredit ? AppTheme.emerald : AppTheme.rose,
            ),
          ),
          const SizedBox(width: 4),
          Icon(LucideIcons.chevronRight, size: 15, color: secondary),
        ],
      ),
    );
  }

  Future<void> _archiveAccount(
    BuildContext context,
    WidgetRef ref,
    Account account,
    double balance,
    double locked,
  ) async {
    if (locked > 0) {
      await showErrorAlert(
        context,
        title: 'Tidak Dapat Diarsipkan',
        message:
            'Dompet "${account.name}" masih memiliki dana sebesar ${formatCurrency(locked)} yang terkunci di rencana aktif. Tarik atau cairkan rencana tersebut terlebih dahulu.',
      );
      return;
    }

    final balanceWarning = balance != 0
        ? '\n\nPerhatian: Dompet ini masih memiliki saldo ${formatCurrency(balance)}. Mengarsipkannya akan mengeluarkan saldo ini dari Total Kekayaan Bersih.'
        : '';

    final confirm = await showConfirmAlert(
      context,
      title: 'Arsipkan Dompet?',
      message: 'Dompet "${account.name}" akan dinonaktifkan dari daftar aktif.$balanceWarning',
      confirmText: 'Ya, Arsipkan',
      confirmColor: AppTheme.rose,
    );
    if (!confirm) return;

    await ref.read(databaseProvider).archiveAccount(account.id);
    HapticFeedback.mediumImpact();
    invalidateFinancialData(ref);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Dompet "${account.name}" diarsipkan')),
      );
      context.pop();
    }
  }
}
