import 'package:fintrack/core/database/app_database.dart';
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
    final recurringAsync = ref.watch(recurringProvider);
    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      appBar: AppBar(
        backgroundColor: AppTheme.bgSlate,
        title: const Text('Tagihan Rutin', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(icon: const Icon(Icons.add_rounded), onPressed: () => context.push('/recurring/new')),
        ],
      ),
      body: recurringAsync.when(
        data: (list) {
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: AppTheme.borderSlate)), child: const Icon(Icons.receipt_long_outlined, size: 40, color: AppTheme.textSlate500)),
                  const SizedBox(height: 16),
                  const Text('Belum ada tagihan rutin', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 6),
                  const Text('Tambahkan tagihan bulanan seperti listrik, internet, atau cicilan.\nAplikasi akan ingatkan H-7, H-0, dan overdue.', style: TextStyle(fontSize: 12, color: AppTheme.textSlate500), textAlign: TextAlign.center),
                  const SizedBox(height: 20),
                  FilledButton.icon(onPressed: () => context.push('/recurring/new'), icon: const Icon(Icons.add), label: const Text('Tambah Tagihan Rutin'), style: FilledButton.styleFrom(backgroundColor: AppTheme.royalBlue)),
                ]),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final r = list[i];
              return _RecurringCard(r: r);
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error $e')),
      ),
      floatingActionButton: recurringAsync.maybeWhen(data: (l) => l.isNotEmpty ? FloatingActionButton(onPressed: () => context.push('/recurring/new'), backgroundColor: AppTheme.royalBlue, child: const Icon(Icons.add, color: Colors.white)) : null, orElse: () => null),
    );
  }
}

class _RecurringCard extends ConsumerWidget {
  const _RecurringCard({required this.r});
  final RecurringTransaction r;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<List<dynamic>>(
      future: Future.wait([
        ref.read(databaseProvider).getAccountById(r.accountId),
        r.categoryId != null ? ref.read(databaseProvider).getCategoryById(r.categoryId!) : Future.value(null),
      ]),
      builder: (ctx, snap) {
        final acc = snap.data?[0] as Account?;
        final cat = snap.data?[1] as Category?;
        final dueText = 'Jatuh tempo tiap tgl ${r.dayOfMonth}';
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppTheme.borderSlate)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: AppTheme.royalBlueSoftBg, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.receipt_long, size: 16, color: AppTheme.royalBlue)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                const SizedBox(height: 2),
                Text('${cat?.name ?? 'Tanpa kategori'} • ${acc?.name ?? '-'} • $dueText', style: const TextStyle(fontSize: 11, color: AppTheme.textSlate500), maxLines: 1, overflow: TextOverflow.ellipsis),
              ])),
              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: r.isActive ? AppTheme.emeraldBg : AppTheme.bgSlate, borderRadius: BorderRadius.circular(20)), child: Text(r.isActive ? 'Aktif' : 'Nonaktif', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: r.isActive ? AppTheme.emerald : AppTheme.textSlate500))),
            ]),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(formatCurrency(r.amount), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w900, fontSize: 14, color: AppTheme.royalBlue)),
              Row(children: [
                OutlinedButton(onPressed: () => context.push('/recurring/${r.id}/edit'), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), minimumSize: Size.zero, side: const BorderSide(color: AppTheme.borderSlate)), child: const Text('Edit', style: TextStyle(fontSize: 12))),
                const SizedBox(width: 8),
                FilledButton(onPressed: () => _confirmDelete(context, ref, r), style: FilledButton.styleFrom(backgroundColor: AppTheme.roseBg, foregroundColor: AppTheme.rose, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), minimumSize: Size.zero, elevation: 0), child: const Text('Hapus', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
              ]),
            ]),
          ]),
        );
      },
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, RecurringTransaction r) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Hapus tagihan rutin?'),
      content: Text('"${r.name}" akan dihapus permanen. Banner pengingat tidak akan muncul lagi.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')), FilledButton(onPressed: () => Navigator.pop(ctx, true), style: FilledButton.styleFrom(backgroundColor: AppTheme.rose), child: const Text('Hapus'))],
    ));
    if (ok != true) return;
    await ref.read(databaseProvider).deleteRecurring(r.id);
    ref.invalidate(recurringProvider);
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tagihan rutin dihapus')));
  }
}
