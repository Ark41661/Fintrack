import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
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
      appBar: AppBar(title: const Text('Tambah Cepat & Template')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: _QuickTypeButton(
                  icon: Icons.arrow_downward,
                  label: 'Pemasukan',
                  color: AppTheme.emerald,
                  onTap: () => context.push(
                    '/transaction/new',
                    extra: {'type': TransactionTypes.income},
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickTypeButton(
                  icon: Icons.arrow_upward,
                  label: 'Pengeluaran',
                  color: AppTheme.rose,
                  onTap: () => context.push(
                    '/transaction/new',
                    extra: {'type': TransactionTypes.expense},
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickTypeButton(
                  icon: Icons.swap_horiz,
                  label: 'Transfer',
                  color: AppTheme.royalBlue,
                  onTap: () => context.push(
                    '/transaction/new',
                    extra: {'type': TransactionTypes.transfer},
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Template Transaksi 1-Tap',
                  style: Theme.of(context).textTheme.titleMedium),
              IconButton(
                icon: const Icon(Icons.add),
                tooltip: 'Tambah template',
                onPressed: () => _addTemplate(context, ref),
              ),
            ],
          ),
          const SizedBox(height: 8),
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
                  return InputChip(
                    label: Text('${t.name} • ${formatCurrency(t.amount)}'),
                    onPressed: () => context.push(
                      '/transaction/new',
                      extra: {
                        'type': TransactionTypes.expense,
                        'amount': t.amount,
                        'categoryId': t.categoryId,
                        'accountId': t.accountId,
                        'note': t.name,
                      },
                    ),
                    onDeleted: () async {
                      await ref.read(databaseProvider).deleteTemplate(t.id);
                      ref.invalidate(quickTemplatesProvider);
                    },
                  );
                }).toList(),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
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

    final categories =
        await ref.read(databaseProvider).getCategoriesByType(CategoryTypes.expense);
    final accounts = await ref.read(databaseProvider).getActiveAccounts();
    if (!context.mounted) {
      nameController.dispose();
      amountController.dispose();
      return;
    }

    if (accounts.isEmpty) {
      nameController.dispose();
      amountController.dispose();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Buat rekening terlebih dahulu sebelum membuat template.')),
      );
      return;
    }

    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Template Baru'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Nama Template'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountController,
                  decoration: const InputDecoration(labelText: 'Nominal', prefixText: 'Rp '),
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsFormatter()],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: categories
                      .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) => categoryId = v,
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(labelText: 'Rekening'),
                  items: accounts
                      .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (v) => accountId = v,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan')),
          ],
        ),
      );

      final parsedAmount =
          double.tryParse(amountController.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      if (result == true &&
          nameController.text.trim().isNotEmpty &&
          parsedAmount > 0 &&
          categoryId != null &&
          accountId != null) {
        await ref.read(databaseProvider).insertTemplate(
              QuickTemplatesCompanion.insert(
                id: const Uuid().v4(),
                name: nameController.text.trim(),
                amount: parsedAmount,
                categoryId: categoryId!,
                accountId: accountId!,
              ),
            );
        ref.invalidate(quickTemplatesProvider);
      }
    } finally {
      nameController.dispose();
      amountController.dispose();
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
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Icon(icon, color: color, size: 32),
              const SizedBox(height: 8),
              Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}
