import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class RecurringListScreen extends ConsumerWidget {
  const RecurringListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recurringAsync = ref.watch(allRecurringProvider);
    final accounts = ref.watch(allAccountsProvider).valueOrNull ?? <Account>[];
    final categories = ref.watch(allCategoriesProvider).valueOrNull ?? <Category>[];
    final accountsById = {for (final a in accounts) a.id: a};
    final categoriesById = {for (final c in categories) c.id: c};

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        title: const Text('Tagihan & Transaksi Rutin',
            style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            onPressed: () => context.push('/recurring/new'),
          ),
        ],
      ),
      body: recurringAsync.when(
        data: (list) {
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceCard(context),
                        shape: BoxShape.circle,
                        border: Border.all(color: AppTheme.borderColor(context)),
                      ),
                      child: Icon(
                        Icons.receipt_long_outlined,
                        size: 40,
                        color: AppTheme.secondaryText(context),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Belum ada tagihan rutin',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tambahkan tagihan bulanan seperti listrik, internet, cicilan, atau pemasukan rutin.',
                      style: TextStyle(fontSize: 12, color: AppTheme.secondaryText(context)),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () => context.push('/recurring/new'),
                      icon: const Icon(Icons.add),
                      label: const Text('Tambah Tagihan Rutin'),
                      style: FilledButton.styleFrom(backgroundColor: AppTheme.royalBlue),
                    ),
                  ],
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final r = list[i];
              return _RecurringCard(
                r: r,
                accountName: accountsById[r.accountId]?.name ?? '-',
                categoryName: r.categoryId != null
                    ? categoriesById[r.categoryId]?.name ?? 'Tanpa kategori'
                    : 'Tanpa kategori',
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
      floatingActionButton: recurringAsync.maybeWhen(
        data: (l) => l.isNotEmpty
            ? FloatingActionButton(
                onPressed: () => context.push('/recurring/new'),
                backgroundColor: AppTheme.royalBlue,
                child: const Icon(Icons.add, color: Colors.white),
              )
            : null,
        orElse: () => null,
      ),
    );
  }
}

class _RecurringCard extends ConsumerWidget {
  const _RecurringCard({
    required this.r,
    required this.accountName,
    required this.categoryName,
  });

  final RecurringTransaction r;
  final String accountName;
  final String categoryName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isIncome = r.type == TransactionTypes.income;
    final dueText = 'Tiap tgl ${r.dayOfMonth}';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (isIncome ? AppTheme.emerald : AppTheme.royalBlue)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isIncome ? Icons.arrow_downward : Icons.receipt_long,
                  size: 16,
                  color: isIncome ? AppTheme.emerald : AppTheme.royalBlue,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    const SizedBox(height: 2),
                    Text(
                      '$categoryName • $accountName • $dueText',
                      style: TextStyle(fontSize: 11, color: AppTheme.secondaryText(context)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: r.isActive
                      ? AppTheme.emerald.withValues(alpha: 0.14)
                      : AppTheme.scaffoldBg(context),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  r.isActive ? 'Aktif' : 'Nonaktif',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: r.isActive ? AppTheme.emerald : AppTheme.secondaryText(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formatCurrency(r.amount),
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  color: isIncome ? AppTheme.emerald : AppTheme.royalBlue,
                ),
              ),
              Row(
                children: [
                  OutlinedButton(
                    onPressed: () => context.push('/recurring/${r.id}/edit'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      minimumSize: Size.zero,
                    ),
                    child: const Text('Edit', style: TextStyle(fontSize: 12)),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => _confirmDelete(context, ref, r),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.rose.withValues(alpha: 0.14),
                      foregroundColor: AppTheme.rose,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      minimumSize: Size.zero,
                      elevation: 0,
                    ),
                    child: const Text('Hapus', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    RecurringTransaction r,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus tagihan rutin?'),
        content: Text('"${r.name}" akan dihapus permanen.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.rose),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(databaseProvider).deleteRecurring(r.id);
    invalidateFinancialData(ref);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tagihan rutin dihapus')),
      );
    }
  }
}
