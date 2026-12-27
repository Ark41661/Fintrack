import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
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
        title: Text('Budget ${date_util.formatMonth(now)}'),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.plus, size: 21),
            onPressed: () => context.push('/budgets/new'),
          ),
        ],
      ),
      body: budgetsAsync.when(
        data: (budgets) {
          if (budgets.isEmpty) {
            return EmptyState(
              icon: LucideIcons.chartPie,
              message:
                  'Belum ada batas anggaran bulan ini.\nAtur budget per kategori agar belanja terkontrol.',
              action: FilledButton.icon(
                onPressed: () => context.push('/budgets/new'),
                icon: const Icon(LucideIcons.plus, size: 17),
                label: const Text('Tambah Budget'),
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
            ? FloatingActionButton.extended(
                onPressed: () => context.push('/budgets/new'),
                backgroundColor: AppTheme.accentPrimary(context),
                foregroundColor: AppTheme.accentOnPrimary(context),
                icon: const Icon(LucideIcons.plus, size: 18),
                label: const Text('Tambah Budget', style: TextStyle(fontWeight: FontWeight.w700)),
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
    final secondary = AppTheme.secondaryText(context);

    final Color col;
    final String status;
    if (pct <= 0.70) {
      col = AppTheme.emerald;
      status = 'Aman';
    } else if (pct <= 0.89) {
      col = AppTheme.amber;
      status = 'Waspada';
    } else if (pct <= 1.0) {
      col = const Color(0xFFEA580C);
      status = 'Kritis';
    } else {
      col = AppTheme.rose;
      status = 'Over ${formatCompactCurrency(spent - budget.amount)}';
    }

    return ObsidianCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: (category != null ? Color(category.color) : AppTheme.emerald)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Center(
                  child: category != null
                      ? CategoryIconView(
                          iconName: category.icon,
                          color: Color(category.color),
                          size: 18,
                        )
                      : const Icon(LucideIcons.tag, size: 17, color: AppTheme.emerald),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  category?.name ?? 'Kategori',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: col.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  status,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: col),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: pct.clamp(0.0, 1.0).toDouble(),
              minHeight: 7,
              backgroundColor: AppTheme.subtleFill(context),
              valueColor: AlwaysStoppedAnimation(col),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${formatCurrency(spent)} / ${formatCurrency(budget.amount)}',
                style: AppTheme.moneyStyle(
                  context,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: secondary,
                ),
              ),
              Text(
                '$pctLabel%',
                style: AppTheme.moneyStyle(
                  context,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: col,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () => _editBudget(context, ref),
                icon: const Icon(LucideIcons.pencil, size: 14),
                label: const Text('Edit', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: Size.zero,
                ),
              ),
              TextButton.icon(
                onPressed: () => _deleteBudget(context, ref),
                icon: const Icon(LucideIcons.trash2, size: 14),
                label: const Text('Hapus', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.rose,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: Size.zero,
                ),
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
      final amt = evaluateAmountExpression(ctrl.text);
      if (amt <= 0) return;
      await ref.read(databaseProvider).upsertBudget(BudgetsCompanion.insert(
            id: budget.id,
            categoryId: budget.categoryId,
            amount: amt,
            month: budget.month,
            year: budget.year,
          ));
      invalidateFinancialData(ref);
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

  Future<void> _save() async {
    final amount = evaluateAmountExpression(_amountController.text);
    if (amount <= 0 || _categoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih kategori & masukkan batas nominal > Rp 0')),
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
      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (mounted) {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Budget ditambahkan'),
            backgroundColor: AppTheme.emerald,
          ),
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
      appBar: AppBar(title: const Text('Tambah Anggaran')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          ObsidianCard(
            color: AppTheme.emerald.withValues(alpha: 0.10),
            padding: const EdgeInsets.all(14),
            child: const Row(
              children: [
                Icon(LucideIcons.info, size: 17, color: AppTheme.emerald),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Anggaran bulanan memicu peringatan otomatis saat terpakai 70%, 90%, dan 100%, serta mengaktifkan Laju Belanja (Spending Pace).',
                    style: TextStyle(fontSize: 11.5, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ObsidianCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  'Batas Anggaran Bulanan (Rp)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.secondaryText(context),
                  ),
                ),
                const SizedBox(height: 4),
                BigAmountField(controller: _amountController),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text('Pilih Kategori',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          cats.when(
            data: (categories) => GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.55,
              children: categories.map((cat) {
                final sel = _categoryId == cat.id;
                final col = Color(cat.color);
                return InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _categoryId = cat.id);
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: sel ? col : AppTheme.surfaceCard(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: sel ? col : AppTheme.hairline(context)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CategoryIconView(
                          iconName: cat.icon,
                          color: sel ? Colors.white : col,
                          size: 18,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          cat.name,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: sel ? Colors.white : AppTheme.primaryText(context),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('Error: $e'),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _loading ? null : _save,
              icon: _loading
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.check, size: 17),
              label: const Text('Simpan Anggaran'),
            ),
          ),
        ],
      ),
    );
  }
}
