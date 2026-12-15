import 'package:drift/drift.dart' hide Column;
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

class QuickAddSheet extends ConsumerWidget {
  const QuickAddSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final templatesAsync = ref.watch(quickTemplatesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Tambah Cepat')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: _QuickTypeButton(
                  icon: Icons.arrow_downward,
                  label: 'Pemasukan',
                  color: Colors.green,
                  onTap: () => context.push('/transaction/new', extra: {'type': TransactionTypes.income}),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickTypeButton(
                  icon: Icons.arrow_upward,
                  label: 'Pengeluaran',
                  color: Colors.red,
                  onTap: () => context.push('/transaction/new', extra: {'type': TransactionTypes.expense}),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickTypeButton(
                  icon: Icons.swap_horiz,
                  label: 'Transfer',
                  color: Colors.blue,
                  onTap: () => context.push('/transaction/new', extra: {'type': TransactionTypes.transfer}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Quick Templates', style: Theme.of(context).textTheme.titleMedium),
              IconButton(
                icon: const Icon(Icons.add),
                onPressed: () => _addTemplate(context, ref),
              ),
            ],
          ),
          templatesAsync.when(
            data: (templates) {
              if (templates.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Belum ada template. Tambahkan untuk pencatatan 1-tap.'),
                );
              }
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: templates.map((t) {
                  return ActionChip(
                    label: Text('${t.name} Rp${t.amount.toStringAsFixed(0)}'),
                    onPressed: () => context.push('/transaction/new', extra: {
                      'type': TransactionTypes.expense,
                      'amount': t.amount,
                      'categoryId': t.categoryId,
                      'accountId': t.accountId,
                      'note': t.name,
                    }),
                  );
                }).toList(),
              );
            },
            loading: () => const CircularProgressIndicator(),
            error: (e, _) => Text('Error: $e'),
          ),
        ],
      ),
    );
  }

  Future<void> _addTemplate(BuildContext context, WidgetRef ref) async {
    final nameController = TextEditingController();
    final amountController = TextEditingController();
    String? categoryId;
    String? accountId;

    final categories = await ref.read(databaseProvider).getCategoriesByType(CategoryTypes.expense);
    final accounts = await ref.read(databaseProvider).getActiveAccounts();
    if (!context.mounted) return;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Template Baru'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Nama')),
            TextField(controller: amountController, decoration: const InputDecoration(labelText: 'Nominal', prefixText: 'Rp ')),
            DropdownButtonFormField<String>(
              decoration: const InputDecoration(labelText: 'Kategori'),
              items: categories.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
              onChanged: (v) => categoryId = v,
            ),
            DropdownButtonFormField<String>(
              decoration: const InputDecoration(labelText: 'Rekening'),
              items: accounts.map((a) => DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
              onChanged: (v) => accountId = v,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan')),
        ],
      ),
    );

    if (result == true && categoryId != null && accountId != null) {
      await ref.read(databaseProvider).insertTemplate(
            QuickTemplatesCompanion.insert(
              id: const Uuid().v4(),
              name: nameController.text,
              amount: double.tryParse(amountController.text) ?? 0,
              categoryId: categoryId!,
              accountId: accountId!,
            ),
          );
      ref.invalidate(quickTemplatesProvider);
    }
  }
}

class _QuickTypeButton extends StatelessWidget {
  const _QuickTypeButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Icon(icon, color: color, size: 32),
              const SizedBox(height: 8),
              Text(label, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
