import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class AccountDetailScreen extends ConsumerStatefulWidget {
  const AccountDetailScreen({super.key, required this.accountId});

  final String accountId;

  @override
  ConsumerState<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends ConsumerState<AccountDetailScreen> {
  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: ref.read(databaseProvider).getAccountById(widget.accountId),
      builder: (context, accountSnapshot) {
        if (!accountSnapshot.hasData) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final account = accountSnapshot.data!;
        return Scaffold(
          appBar: AppBar(
            title: Text(account.name),
            actions: [
              IconButton(
                icon: const Icon(Icons.edit),
                onPressed: () => context.push('/accounts/${account.id}/edit'),
              ),
            ],
          ),
          body: FutureBuilder<double>(
            future: ref
                .read(balanceCalculatorProvider)
                .calculateAccountBalance(account.id),
            builder: (context, balanceSnapshot) {
              final balance = balanceSnapshot.data ?? 0;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Text('Saldo Saat Ini',
                              style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 8),
                          Text(
                            formatCurrency(balance),
                            style: Theme.of(context)
                                .textTheme
                                .headlineMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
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
                          onPressed: () => _showAdjustDialog(context, balance),
                          icon: const Icon(Icons.tune),
                          label: const Text('Koreksi Saldo'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await ref
                                .read(databaseProvider)
                                .archiveAccount(account.id);
                            invalidateFinancialData(ref);
                            if (context.mounted) context.pop();
                          },
                          icon: const Icon(Icons.archive),
                          label: const Text('Arsipkan'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text('Riwayat Mutasi',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  FutureBuilder(
                    future: ref
                        .read(databaseProvider)
                        .getTransactionsForAccount(account.id),
                    builder: (context, txSnapshot) {
                      final txs = txSnapshot.data ?? [];
                      if (txs.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: Text('Belum ada transaksi')),
                        );
                      }
                      return Column(
                        children: txs.map((tx) {
                          final isCredit = tx.type == TransactionTypes.income ||
                              (tx.type == TransactionTypes.transfer &&
                                  tx.toAccountId == account.id) ||
                              (tx.type == TransactionTypes.adjustment &&
                                  tx.amount > 0);
                          return Card(
                            child: ListTile(
                              onTap: () async {
                                // show detail
                                final detail = await showModalBottomSheet(
                                  context: context,
                                  isScrollControlled: true,
                                  backgroundColor: Colors.transparent,
                                  builder: (_) => Container(
                                    decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
                                    padding: const EdgeInsets.all(16),
                                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children:[
                                      Center(child: Container(width:40, height:4, decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(20)))),
                                      const SizedBox(height:12),
                                      Text(tx.note.isEmpty? tx.type: tx.note, style: const TextStyle(fontWeight: FontWeight.w800)),
                                      Text(date_util.formatDateTime(tx.date), style: const TextStyle(fontSize:11, color: Colors.grey)),
                                      const SizedBox(height:8),
                                      Text(formatCurrency(tx.amount), style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w900, color: isCredit? Colors.green: Colors.red)),
                                    ]),
                                  ),
                                );
                              },
                              title: Text(
                                  tx.note.isNotEmpty ? tx.note : tx.type),
                              subtitle: Text(date_util.formatDateTime(tx.date)),
                              trailing: Row(mainAxisSize: MainAxisSize.min, children:[
                                Text(
                                  '${isCredit ? '+' : '-'}${formatCurrency(tx.amount)}',
                                  style: TextStyle(
                                    color: isCredit ? Colors.green : Colors.red,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                                const SizedBox(width:4),
                                const Icon(Icons.chevron_right, size:14),
                              ]),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _showAdjustDialog(BuildContext context, double currentBalance) async {
    final controller = TextEditingController(
      text: formatRupiahNoSymbol(currentBalance),
    );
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
      final physical = double.tryParse(controller.text.replaceAll(RegExp(r'[^0-9]'),'')) ?? 0;
      try {
        await ref.read(transactionServiceProvider).adjustBalance(
              accountId: widget.accountId,
              physicalBalance: physical,
              date: DateTime.now(),
            );
        invalidateFinancialData(ref);
        setState(() {});
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Saldo berhasil disesuaikan')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.toString())),
          );
        }
      }
    }
  }
}
