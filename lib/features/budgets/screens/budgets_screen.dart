import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final budgetsAsync = ref.watch(budgetsProvider((year: now.year, month: now.month)));

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        title: Text(
          'Budget ${date_util.formatMonth(now)}',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            onPressed: () => context.push('/budgets/new'),
          ),
        ],
      ),
      body: budgetsAsync.when(
        data: (budgets) {
          if (budgets.isEmpty) {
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
                        Icons.pie_chart_outline,
                        size: 40,
                        color: AppTheme.secondaryText(context),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Belum ada batas anggaran',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Atur budget per kategori agar pengeluaran\nlebih terkontrol tiap bulan.',
                      style: TextStyle(fontSize: 12, color: AppTheme.secondaryText(context)),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () => context.push('/budgets/new'),
                      icon: const Icon(Icons.add),
                      label: const Text('Tambah Budget'),
                      style: FilledButton.styleFrom(backgroundColor: AppTheme.royalBlue),
                    ),
                  ],
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            itemCount: budgets.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) => _BudgetCard(budget: budgets[index]),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
      floatingActionButton: budgetsAsync.maybeWhen(
        data: (l) => l.isNotEmpty
            ? FloatingActionButton(
                onPressed: () => context.push('/budgets/new'),
                backgroundColor: AppTheme.royalBlue,
                child: const Icon(Icons.add, color: Colors.white),
              )
            : null,
        orElse: () => null,
      ),
    );
  }
}

class _BudgetCard extends ConsumerWidget {
  const _BudgetCard({required this.budget});
  final Budget budget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(allCategoriesProvider).valueOrNull ?? <Category>[];
    final txs = ref.watch(transactionsProvider).valueOrNull ?? <Transaction>[];
    final category = cats.where((c) => c.id == budget.categoryId).firstOrNull;
    final spent = txs
        .where((t) =>
            t.type == TransactionTypes.expense &&
            t.categoryId == budget.categoryId &&
            t.date.month == budget.month &&
            t.date.year == budget.year)
        .fold<double>(0, (s, t) => s + t.amount);
    final pct = budget.amount > 0 ? spent / budget.amount : 0.0;
    final pctLabel = (pct * 100).toStringAsFixed(0);

    final Color col;
    final String status;
    if (pct <= 0.70) {
      col = AppTheme.emerald;
      status = 'Aman';
    } else if (pct <= 0.89) {
      col = const Color(0xFFF59E0B);
      status = 'Waspada';
    } else if (pct <= 1.0) {
      col = const Color(0xFFFB923C);
      status = 'Kritis';
    } else {
      col = AppTheme.rose;
      status = 'Jebol • Over ${formatCurrency(spent - budget.amount)}';
    }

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
                  color: AppTheme.royalBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.category_outlined, size: 16, color: AppTheme.royalBlue),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  category?.name ?? 'Kategori',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: col.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: col),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: pct.clamp(0.0, 1.0).toDouble(),
              minHeight: 8,
              backgroundColor: AppTheme.scaffoldBg(context),
              valueColor: AlwaysStoppedAnimation(col),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${formatCurrency(spent)} / ${formatCurrency(budget.amount)}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '$pctLabel%',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: col,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              OutlinedButton(
                onPressed: () => _editBudget(context, ref),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: Size.zero,
                ),
                child: const Text('Edit', style: TextStyle(fontSize: 12)),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => _deleteBudget(context, ref),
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
    );
  }

  Future<void> _deleteBudget(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus budget?'),
        content: const Text('Budget kategori ini akan dihapus untuk bulan ini.'),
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
    await ref.read(databaseProvider).deleteBudget(budget.id);
    invalidateFinancialData(ref);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Budget dihapus')),
      );
    }
  }

  Future<void> _editBudget(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController(text: formatRupiahNoSymbol(budget.amount));
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Edit Budget'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(labelText: 'Batas Budget', prefixText: 'Rp '),
            keyboardType: TextInputType.number,
            inputFormatters: [ThousandsFormatter()],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan')),
          ],
        ),
      );
      if (ok != true) return;
      final amt = double.tryParse(ctrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      if (amt <= 0) return;
      await ref.read(databaseProvider).upsertBudget(BudgetsCompanion.insert(
            id: budget.id,
            categoryId: budget.categoryId,
            amount: amt,
            month: budget.month,
            year: budget.year,
          ));
      invalidateFinancialData(ref);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Budget diperbarui')),
        );
      }
    } finally {
      ctrl.dispose();
    }
  }
}

class BudgetFormScreen extends ConsumerStatefulWidget {
  const BudgetFormScreen({super.key});
  @override
  ConsumerState<BudgetFormScreen> createState() => _BudgetFormScreenState();
}

class _BudgetFormScreenState extends ConsumerState<BudgetFormScreen> {
  final _amountController = TextEditingController();
  String? _categoryId;
  bool _loading = false;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  double _parse(String v) =>
      double.tryParse(v.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Future<void> _save() async {
    final amount = _parse(_amountController.text);
    if (amount <= 0 || _categoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lengkapi kategori & nominal > 0')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final now = DateTime.now();
      final existing =
          await ref.read(databaseProvider).getBudgetsForMonth(now.month, now.year);
      if (existing.any((b) => b.categoryId == _categoryId)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Budget kategori ini sudah ada bulan ini. Edit dari daftar.'),
            ),
          );
        }
        return;
      }
      await ref.read(databaseProvider).upsertBudget(BudgetsCompanion.insert(
            id: const Uuid().v4(),
            categoryId: _categoryId!,
            amount: amount,
            month: now.month,
            year: now.year,
          ));
      invalidateFinancialData(ref);
      if (mounted) {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Budget ditambahkan')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cats = ref.watch(expenseCategoriesProvider);
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        title: const Text('Tambah Budget', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.royalBlue.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.royalBlue.withValues(alpha: 0.25)),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, size: 16, color: AppTheme.royalBlue),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Budget bulanan memicu peringatan otomatis saat terpakai 70%, 90%, dan 100%.',
                    style: TextStyle(fontSize: 11, color: AppTheme.royalBlue),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          cats.when(
            data: (categories) => DropdownButtonFormField<String>(
              initialValue: _categoryId,
              decoration: const InputDecoration(labelText: 'Kategori *'),
              items: categories
                  .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                  .toList(),
              onChanged: (v) => setState(() => _categoryId = v),
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('Error: $e'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amountController,
            decoration: const InputDecoration(
              labelText: 'Batas Budget Bulanan *',
              prefixText: 'Rp ',
            ),
            keyboardType: TextInputType.number,
            inputFormatters: [ThousandsFormatter()],
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _loading ? null : _save,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.royalBlue,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: _loading
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Text('Simpan'),
          ),
        ],
      ),
    );
  }
}
