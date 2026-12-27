import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/app_alert.dart';
import 'package:fintrack/features/accounts/widgets/account_modal.dart';
import 'package:fintrack/features/transactions/widgets/transaction_detail_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class AccountDetailScreen extends ConsumerWidget {
  const AccountDetailScreen({super.key, required this.accountId});

  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(allAccountsProvider);
    final balancesMap = ref.watch(accountBalancesProvider).valueOrNull ?? {};
    final lockedMap = ref.watch(accountLockedAmountsProvider).valueOrNull ?? {};
    final allTxs = ref.watch(transactionsProvider).valueOrNull ?? <Transaction>[];

    return accountsAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('Error: $e'))),
      data: (accounts) {
        final account = accounts.where((a) => a.id == accountId).firstOrNull;
        if (account == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Rekening')),
            body: const Center(child: Text('Rekening tidak ditemukan')),
          );
        }

        final balance = balancesMap[account.id] ?? account.initialBalance;
        final locked = lockedMap[account.id] ?? 0;
        final free = (balance - locked).clamp(0.0, double.infinity).toDouble();
        final txs = allTxs
            .where((t) => t.accountId == account.id || t.toAccountId == account.id)
            .toList();

        return Scaffold(
          appBar: AppBar(
            title: Text(account.name),
            actions: [
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'Edit rekening',
                onPressed: () => showAccountModal(context, ref, accountId: account.id),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text('Saldo Saat Ini', style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 6),
                      Text(
                        formatCurrency(balance),
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontFamily: 'monospace',
                            ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Column(
                            children: [
                              const Text(
                                'Bebas Terpakai',
                                style: TextStyle(fontSize: 11, color: AppTheme.emerald),
                              ),
                              Text(
                                formatCurrency(free),
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.emerald,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              const Text(
                                'Terkunci Rencana',
                                style: TextStyle(fontSize: 11, color: AppTheme.amber),
                              ),
                              Text(
                                formatCurrency(locked),
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.amber,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _showAdjustDialog(context, ref, balance),
                      icon: const Icon(Icons.tune),
                      label: const Text('Koreksi Saldo'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: account.isActive
                          ? () => _archiveAccount(context, ref, account, balance, locked)
                          : null,
                      icon: const Icon(Icons.archive_outlined),
                      label: Text(account.isActive ? 'Arsipkan' : 'Diarsipkan'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text('Riwayat Mutasi (${txs.length})',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (txs.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('Belum ada transaksi')),
                )
              else
                Column(
                  children: txs.map((tx) {
                    final isCredit = tx.type == TransactionTypes.income ||
                        (tx.type == TransactionTypes.transfer &&
                            tx.toAccountId == account.id) ||
                        (tx.type == TransactionTypes.adjustment && tx.amount > 0);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        onTap: () => showTransactionDetailModal(context, ref, tx),
                        title: Text(
                          tx.note.isNotEmpty
                              ? tx.note
                              : TransactionTypes.label(tx.type),
                        ),
                        subtitle: Text(date_util.formatDateTime(tx.date)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${isCredit ? '+' : '-'}${formatCurrency(tx.amount.abs())}',
                              style: TextStyle(
                                color: isCredit ? AppTheme.emerald : AppTheme.rose,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'monospace',
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.chevron_right, size: 16),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        );
      },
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
            'Rekening "${account.name}" masih memiliki dana sebesar ${formatCurrency(locked)} yang terkunci di rencana aktif. Tarik atau cairkan rencana tersebut terlebih dahulu.',
      );
      return;
    }

    final balanceWarning = balance != 0
        ? '\n\nPerhatian: Rekening ini masih memiliki saldo ${formatCurrency(balance)}. Mengarsipkannya akan mengeluarkan saldo ini dari Total Kekayaan Bersih.'
        : '';

    final confirm = await showConfirmAlert(
      context,
      title: 'Arsipkan Rekening?',
      message: 'Rekening "${account.name}" akan dinonaktifkan dari daftar aktif.$balanceWarning',
      confirmText: 'Ya, Arsipkan',
      confirmColor: AppTheme.rose,
    );
    if (!confirm) return;

    await ref.read(databaseProvider).archiveAccount(account.id);
    invalidateFinancialData(ref);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Rekening "${account.name}" diarsipkan')),
      );
      context.pop();
    }
  }

  Future<void> _showAdjustDialog(
    BuildContext context,
    WidgetRef ref,
    double currentBalance,
  ) async {
    final controller = TextEditingController(
      text: formatRupiahNoSymbol(currentBalance < 0 ? 0 : currentBalance),
    );
    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Koreksi / Sesuaikan Saldo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Saldo di app: ${formatCurrency(currentBalance)}'),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Saldo fisik riil saat ini',
                  prefixText: 'Rp ',
                  hintText: '0',
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandsFormatter()],
                style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sesuaikan')),
          ],
        ),
      );

      if (result == true && context.mounted) {
        final physical =
            double.tryParse(controller.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
        try {
          await ref.read(transactionServiceProvider).adjustBalance(
                accountId: accountId,
                physicalBalance: physical,
                date: DateTime.now(),
              );
          invalidateFinancialData(ref);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Saldo berhasil disesuaikan')),
            );
          }
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
            );
          }
        }
      }
    } finally {
      controller.dispose();
    }
  }
}
