import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class RecurringBanner extends ConsumerWidget {
  const RecurringBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recurringAsync = ref.watch(recurringProvider);
    final txs = ref.watch(transactionsProvider).valueOrNull ?? <Transaction>[];
    final visible = ref.watch(balanceVisibleProvider);

    return recurringAsync.when(
      data: (list) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final items = <_DueItem>[];

        for (final r in list) {
          final paidThisMonth = txs.any((t) =>
              t.note.contains(r.name) &&
              t.date.month == now.month &&
              t.date.year == now.year &&
              (t.amount - r.amount).abs() < 0.01);
          if (paidThisMonth) continue;

          final day = r.dayOfMonth.clamp(1, 28);
          final thisDue = DateTime(now.year, now.month, day);
          if (thisDue.isBefore(today)) {
            final overdueDays = today.difference(thisDue).inDays;
            if (overdueDays <= 30) {
              items.add(_DueItem(r: r, diff: overdueDays, isOverdue: true));
            }
          } else {
            final diff = thisDue.difference(today).inDays;
            if (diff <= 7) {
              items.add(_DueItem(r: r, diff: diff, isOverdue: false));
            }
          }
        }

        if (items.isEmpty) return const SizedBox.shrink();

        items.sort((a, b) {
          if (a.isOverdue && !b.isOverdue) return -1;
          if (!a.isOverdue && b.isOverdue) return 1;
          return a.diff.compareTo(b.diff);
        });

        return Column(
          children: items.take(2).map((e) {
            final r = e.r;
            final isIncome = r.type == TransactionTypes.income;
            final isToday = !e.isOverdue && e.diff == 0;
            final amountLabel = visible ? formatCurrency(r.amount) : '••••';

            final Color border;
            final Color iconCol;
            final Color textCol;
            final String msg;

            if (e.isOverdue) {
              border = const Color(0xFFFECDD3);
              iconCol = AppTheme.rose;
              textCol = AppTheme.rose;
              msg = 'Terlambat ${e.diff} hari • $amountLabel';
            } else if (isToday) {
              border = const Color(0xFFFDBA74);
              iconCol = const Color(0xFFEA580C);
              textCol = const Color(0xFFEA580C);
              msg = 'Jatuh tempo HARI INI • $amountLabel';
            } else {
              border = const Color(0xFFFDE68A);
              iconCol = AppTheme.amber;
              textCol = AppTheme.amberText;
              msg = 'Jatuh tempo ${e.diff} hari lagi • $amountLabel';
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceCard(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: border),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: iconCol.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      e.isOverdue
                          ? Icons.error_outline
                          : isToday
                              ? Icons.warning_amber_rounded
                              : Icons.schedule,
                      size: 16,
                      color: iconCol,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.name,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          msg,
                          style: TextStyle(
                            fontSize: 11,
                            color: textCol,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => _executeRecurring(context, ref, r, isOverdue: e.isOverdue),
                    style: FilledButton.styleFrom(
                      backgroundColor: isIncome
                          ? AppTheme.emerald
                          : (e.isOverdue ? AppTheme.rose : AppTheme.royalBlue),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(
                      isIncome ? 'Catat Masuk' : 'Bayar',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }

  Future<void> _executeRecurring(
    BuildContext context,
    WidgetRef ref,
    RecurringTransaction r, {
    bool isOverdue = false,
  }) async {
    final db = ref.read(databaseProvider);
    final acc = await db.getAccountById(r.accountId);
    if (!context.mounted) return;

    final isIncome = r.type == TransactionTypes.income;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${isIncome ? 'Catat Pemasukan' : 'Bayar'} ${r.name}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Rekening: ${acc?.name ?? 'Rekening'}'),
            const SizedBox(height: 4),
            Text(
              'Nominal: ${formatCurrency(r.amount)}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace'),
            ),
            const SizedBox(height: 8),
            Text(
              isIncome
                  ? 'Saldo di ${acc?.name ?? 'rekening'} akan bertambah dan status bulan ini tercatat.'
                  : (isOverdue
                      ? 'Tagihan terlambat – saldo akan dikurangi dan status bulan ini menjadi Lunas.'
                      : 'Saldo di ${acc?.name ?? 'rekening'} akan berkurang dan status bulan ini menjadi Lunas.'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isIncome ? 'Konfirmasi Catat' : 'Konfirmasi Bayar'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      final svc = ref.read(transactionServiceProvider);
      if (isIncome) {
        final catId = r.categoryId ??
            (await db.getCategoryByName('Lainnya', type: CategoryTypes.income))?.id ??
            '';
        await svc.addIncome(
          accountId: r.accountId,
          amount: r.amount,
          categoryId: catId,
          date: DateTime.now(),
          note: 'Pemasukan rutin: ${r.name}',
        );
      } else {
        final catId = r.categoryId ??
            (await db.getCategoryByName('Tagihan & Utilitas', type: CategoryTypes.expense))?.id ??
            (await db.getCategoryByName('Lainnya', type: CategoryTypes.expense))?.id ??
            '';
        await svc.addExpense(
          accountId: r.accountId,
          amount: r.amount,
          categoryId: catId,
          date: DateTime.now(),
          note: 'Tagihan rutin: ${r.name}',
        );
      }
      invalidateFinancialData(ref);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${r.name} tercatat • saldo terupdate')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal: ${e.toString().replaceFirst('Exception: ', '')}')),
        );
      }
    }
  }
}

class _DueItem {
  const _DueItem({
    required this.r,
    required this.diff,
    required this.isOverdue,
  });

  final RecurringTransaction r;
  final int diff;
  final bool isOverdue;
}
