import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:fintrack/features/plans/widgets/plan_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum _PlanTab { alokasi, anggaran, tagihan, kalkulator }

class PlansScreen extends ConsumerStatefulWidget {
  const PlansScreen({super.key});
  @override
  ConsumerState<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends ConsumerState<PlansScreen> {
  _PlanTab _tab = _PlanTab.alokasi;
  String _filter = 'active';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        title: const Text('Rencana'),
        actions: [
          if (_tab == _PlanTab.alokasi)
            IconButton(
              icon: const Icon(LucideIcons.plus, size: 21),
              tooltip: 'Buat kantong rencana',
              onPressed: () => showPlanModal(context, ref, mode: PlanModalMode.create),
            ),
          if (_tab == _PlanTab.anggaran)
            IconButton(
              icon: const Icon(LucideIcons.plus, size: 21),
              tooltip: 'Tambah anggaran',
              onPressed: () => context.push('/budgets/new'),
            ),
          if (_tab == _PlanTab.tagihan)
            IconButton(
              icon: const Icon(LucideIcons.plus, size: 21),
              tooltip: 'Tambah tagihan',
              onPressed: () => context.push('/recurring/new'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => invalidateFinancialData(ref),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
          children: [
            PillSegmentedBar<_PlanTab>(
              items: const [
                (value: _PlanTab.alokasi, label: 'Kantong'),
                (value: _PlanTab.anggaran, label: 'Anggaran'),
                (value: _PlanTab.tagihan, label: 'Tagihan'),
                (value: _PlanTab.kalkulator, label: 'Simulasi'),
              ],
              selected: _tab,
              onSelect: (t) => setState(() => _tab = t),
            ),
            const SizedBox(height: 16),
            if (_tab == _PlanTab.alokasi)
              _AlokasiTab(filter: _filter, onFilter: (v) => setState(() => _filter = v)),
            if (_tab == _PlanTab.anggaran) const _AnggaranTab(),
            if (_tab == _PlanTab.tagihan) const _TagihanTab(),
            if (_tab == _PlanTab.kalkulator) const _KalkulatorTab(),
          ],
        ),
      ),
    );
  }
}

class _AlokasiTab extends ConsumerWidget {
  const _AlokasiTab({required this.filter, required this.onFilter});
  final String filter;
  final ValueChanged<String> onFilter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plansAsync = ref.watch(plansProvider);
    final lockedIds = ref.watch(lockedPlanIdsProvider).valueOrNull ?? <String>{};
    final metaMap = ref.watch(planVisualMetaProvider).valueOrNull ?? {};
    final visible = ref.watch(balanceVisibleProvider);
    final secondary = AppTheme.secondaryText(context);

    return plansAsync.when(
      data: (plans) {
        if (plans.isEmpty) {
          return ObsidianCard(
            padding: const EdgeInsets.all(28),
            child: Column(
              children: [
                Icon(LucideIcons.piggyBank, size: 36, color: secondary),
                const SizedBox(height: 10),
                const Text('Belum ada kantong rencana',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(
                  'Kunci dana untuk tujuan penting agar tidak tercampur dengan uang belanja harian.',
                  style: TextStyle(fontSize: 12, color: secondary),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => showPlanModal(context, ref, mode: PlanModalMode.create),
                  icon: const Icon(LucideIcons.plus, size: 18),
                  label: const Text('Buat Kantong Rencana'),
                ),
              ],
            ),
          );
        }

        final active = plans
            .where((p) =>
                p.status == PlanStatus.active ||
                p.status == PlanStatus.overdue ||
                p.status == PlanStatus.funded)
            .toList();
        final completed = plans.where((p) => p.status == PlanStatus.completed).toList();
        final cancelled = plans.where((p) => p.status == PlanStatus.cancelled).toList();
        final shown = switch (filter) {
          'active' => active,
          'completed' => completed,
          'cancelled' => cancelled,
          _ => plans,
        };

        final totalTarget = active.fold<double>(0, (s, p) => s + p.targetAmount);
        final totalCurrent = active.fold<double>(0, (s, p) => s + p.currentAmount);
        final overall =
            totalTarget > 0 ? (totalCurrent / totalTarget).clamp(0.0, 1.0).toDouble() : 0.0;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ObsidianCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total Terkumpul (Kantong Aktif)',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${(overall * 100).round()}%',
                        style: AppTheme.moneyStyle(
                          context,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.emerald,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    visible ? formatCurrency(totalCurrent) : '••••••••',
                    style: AppTheme.moneyStyle(context, fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    visible ? 'dari total target ${formatCurrency(totalTarget)}' : '••••',
                    style: TextStyle(fontSize: 12, color: secondary),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: overall,
                      minHeight: 8,
                      backgroundColor: AppTheme.subtleFill(context),
                      valueColor: const AlwaysStoppedAnimation(AppTheme.emerald),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final f in [
                    ('active', 'Aktif (${active.length})'),
                    ('completed', 'Selesai (${completed.length})'),
                    if (cancelled.isNotEmpty) ('cancelled', 'Batal (${cancelled.length})'),
                    ('all', 'Semua (${plans.length})'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(f.$2),
                        selected: filter == f.$1,
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          onFilter(f.$1);
                        },
                        selectedColor: AppTheme.accentPrimary(context),
                        side: BorderSide.none,
                        backgroundColor: AppTheme.surfaceCard(context),
                        labelStyle: TextStyle(
                          color: filter == f.$1
                              ? AppTheme.accentOnPrimary(context)
                              : secondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (shown.isEmpty)
              ObsidianCard(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    'Tidak ada kantong di filter ini',
                    style: TextStyle(color: secondary, fontSize: 12),
                  ),
                ),
              ),
            for (final plan in shown)
              _PlanCard(
                plan: plan,
                visible: visible,
                isLocked: lockedIds.contains(plan.id),
                iconName: metaMap[plan.id]?.icon ?? 'savings',
                accentColor: Color(metaMap[plan.id]?.color ?? 0xFF059669),
              ),
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }
}

class _PlanCard extends ConsumerWidget {
  const _PlanCard({
    required this.plan,
    required this.visible,
    required this.isLocked,
    required this.iconName,
    required this.accentColor,
  });

  final PlanAllocation plan;
  final bool visible;
  final bool isLocked;
  final String iconName;
  final Color accentColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final completed = plan.status == PlanStatus.completed;
    final cancelled = plan.status == PlanStatus.cancelled;
    final pct = completed
        ? 1.0
        : (plan.targetAmount > 0
            ? (plan.currentAmount / plan.targetAmount).clamp(0.0, 1.0).toDouble()
            : 0.0);
    final days = date_util.daysUntil(plan.deadline);
    final funded = !completed && !cancelled && pct >= 1.0;
    final overdue = !completed && !cancelled && !funded && days < 0;
    final secondary = AppTheme.secondaryText(context);

    final (Color badgeFg, String badgeText, Color barColor) = completed
        ? (AppTheme.emerald, 'Selesai ✓', AppTheme.emerald)
        : cancelled
            ? (secondary, 'Dibatalkan', secondary)
            : funded
                ? (AppTheme.emerald, 'Tercapai 100%', AppTheme.emerald)
                : overdue
                    ? (AppTheme.rose, 'Terlewat ${-days} hari', AppTheme.rose)
                    : (accentColor, days == 0 ? 'Hari ini' : '$days hari lagi', accentColor);

    return ObsidianCard(
      onTap: () => context.push('/plans/${plan.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: barColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Center(
                  child: CategoryIconView(
                    iconName: iconName,
                    color: barColor,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            plan.name,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isLocked) ...[
                          const SizedBox(width: 6),
                          Icon(LucideIcons.lock, size: 14, color: AppTheme.amber),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      badgeText,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: badgeFg),
                    ),
                  ],
                ),
              ),
              Text(
                '${(pct * 100).round()}%',
                style: AppTheme.moneyStyle(
                  context,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: barColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 7,
              backgroundColor: AppTheme.subtleFill(context),
              valueColor: AlwaysStoppedAnimation(barColor),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            visible
                ? (completed
                    ? 'Target ${formatCurrency(plan.targetAmount)} sudah dicairkan'
                    : cancelled
                        ? 'Target ${formatCurrency(plan.targetAmount)} (dibatalkan)'
                        : '${formatCurrency(plan.currentAmount)} / ${formatCurrency(plan.targetAmount)}')
                : '•••• / ••••',
            style: AppTheme.moneyStyle(
              context,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: secondary,
            ),
          ),
          if (!completed && !cancelled) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => showPlanModal(
                      context,
                      ref,
                      mode: PlanModalMode.deposit,
                      plan: plan,
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    child: const Text('Setor', style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: plan.currentAmount > 0
                        ? () => showPlanModal(
                              context,
                              ref,
                              mode: PlanModalMode.withdraw,
                              plan: plan,
                            )
                        : null,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (isLocked) const Icon(LucideIcons.lock, size: 13),
                        if (isLocked) const SizedBox(width: 4),
                        const Text('Tarik', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                ),
                if (funded) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _completeWithCategory(context, ref),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.emerald,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      child: const Text('Cairkan', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _completeWithCategory(BuildContext context, WidgetRef ref) async {
    final cats = await ref.read(databaseProvider).getCategoriesByType(CategoryTypes.expense);
    if (!context.mounted) return;
    String? chosenCatId = cats.where((c) => c.name == 'Lainnya').firstOrNull?.id ??
        (cats.isNotEmpty ? cats.first.id : null);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Cairkan Rencana Dana?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Dana ${formatCurrency(plan.currentAmount)} dari "${plan.name}" akan dicatat sebagai pengeluaran dari rekening sumber.',
                style: const TextStyle(fontSize: 13),
              ),
              if (cats.isNotEmpty) ...[
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  key: ValueKey('complete_cat_$chosenCatId'),
                  initialValue: chosenCatId,
                  decoration: const InputDecoration(labelText: 'Kategori Pengeluaran'),
                  items: cats
                      .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => chosenCatId = v),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: AppTheme.emerald),
              child: const Text('Ya, Cairkan'),
            ),
          ],
        ),
      ),
    );
    if (confirm != true) return;

    try {
      await ref.read(planServiceProvider).completePlan(plan.id, categoryId: chosenCatId);
      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rencana selesai & dana berhasil dicairkan')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal: ${e.toString().replaceFirst('Exception: ', '')}'),
            backgroundColor: AppTheme.rose,
          ),
        );
      }
    }
  }
}

class _AnggaranTab extends ConsumerWidget {
  const _AnggaranTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final prevMonthDate = DateTime(now.year, now.month - 1, 1);
    final budgetsAsync = ref.watch(budgetsProvider((year: now.year, month: now.month)));
    final prevBudgets = ref
            .watch(budgetsProvider((year: prevMonthDate.year, month: prevMonthDate.month)))
            .valueOrNull ??
        <Budget>[];
    final secondary = AppTheme.secondaryText(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Anggaran ${date_util.formatMonth(now)}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: () => context.push('/budgets/new'),
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('Tambah', style: TextStyle(fontSize: 12)),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        budgetsAsync.when(
          data: (budgets) {
            return Column(
              children: [
                if (prevBudgets.isNotEmpty && budgets.length < prevBudgets.length)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ObsidianCard(
                      onTap: () async {
                        final count = await ref.read(databaseProvider).copyBudgetsFromMonth(
                              fromMonth: prevMonthDate.month,
                              fromYear: prevMonthDate.year,
                              toMonth: now.month,
                              toYear: now.year,
                            );
                        HapticFeedback.lightImpact();
                        invalidateFinancialData(ref);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('$count anggaran bulan lalu berhasil disalin')),
                          );
                        }
                      },
                      color: AppTheme.emerald.withValues(alpha: 0.12),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.copy, color: AppTheme.emerald, size: 19),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Salin Anggaran Bulan Lalu',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.emerald,
                                  ),
                                ),
                                Text(
                                  'Tersedia ${prevBudgets.length} budget dari ${date_util.formatMonth(prevMonthDate)}',
                                  style: TextStyle(fontSize: 11, color: secondary),
                                ),
                              ],
                            ),
                          ),
                          const Icon(LucideIcons.chevronRight, color: AppTheme.emerald, size: 18),
                        ],
                      ),
                    ),
                  ),
                if (budgets.isEmpty)
                  ObsidianCard(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Icon(LucideIcons.chartPie, size: 32, color: secondary),
                        const SizedBox(height: 8),
                        const Text('Belum ada anggaran bulan ini',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        const SizedBox(height: 4),
                        Text(
                          'Atur batas belanja per kategori agar Spending Pace & kuota harian aktif.',
                          style: TextStyle(fontSize: 12, color: secondary),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton(
                          onPressed: () => context.push('/budgets/new'),
                          child: const Text('Tambah Budget'),
                        ),
                      ],
                    ),
                  )
                else
                  Column(
                    children: budgets.map((b) => _BudgetInlineCard(budget: b)).toList(),
                  ),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('Error: $e'),
        ),
      ],
    );
  }
}

class _BudgetInlineCard extends ConsumerWidget {
  const _BudgetInlineCard({required this.budget});
  final Budget budget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(allCategoriesProvider).valueOrNull ?? <Category>[];
    final txs = ref.watch(transactionsProvider).valueOrNull ?? <Transaction>[];
    final cat = cats.where((c) => c.id == budget.categoryId).firstOrNull;
    final spent = txs
        .where((t) =>
            t.type == TransactionTypes.expense &&
            t.categoryId == budget.categoryId &&
            t.date.month == budget.month &&
            t.date.year == budget.year)
        .fold<double>(0, (s, t) => s + t.amount);
    final pct = budget.amount > 0 ? spent / budget.amount : 0.0;
    final remaining = budget.amount - spent;

    // Kuota harian tersisa untuk bulan berjalan
    final now = DateTime.now();
    final daysInMonth = DateTime(budget.year, budget.month + 1, 0).day;
    final remainingDays = (daysInMonth - now.day + 1).clamp(1, daysInMonth);
    final dailyAllowance = remaining > 0 ? remaining / remainingDays : 0.0;
    final secondary = AppTheme.secondaryText(context);

    final Color col = pct <= 0.70
        ? AppTheme.emerald
        : pct <= 0.89
            ? AppTheme.amber
            : AppTheme.rose;

    return ObsidianCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (cat != null) ...[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Color(cat.color).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: CategoryIconView(
                      iconName: cat.icon,
                      color: Color(cat.color),
                      size: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cat?.name ?? 'Kategori',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    Text(
                      remaining >= 0
                          ? 'Sisa ${formatCurrency(dailyAllowance)}/hari ($remainingDays hari lagi)'
                          : 'Melebihi batas ${formatCurrency(remaining.abs())}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: remaining >= 0 ? secondary : AppTheme.rose,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${(pct * 100).round()}%',
                style: AppTheme.moneyStyle(context, fontSize: 14, fontWeight: FontWeight.w800, color: col),
              ),
            ],
          ),
          const SizedBox(height: 10),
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
                style: AppTheme.moneyStyle(context, fontSize: 12, fontWeight: FontWeight.w600, color: secondary),
              ),
              Row(
                children: [
                  TextButton(
                    onPressed: () => _edit(context, ref),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                    ),
                    child: const Text('Edit', style: TextStyle(fontSize: 12)),
                  ),
                  TextButton(
                    onPressed: () => _delete(context, ref),
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.rose,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                    ),
                    child: const Text('Hapus', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus budget?'),
        content: const Text('Budget bulan ini akan dihapus.'),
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

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController(text: formatRupiahNoSymbol(budget.amount));
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Edit Budget'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(labelText: 'Batas', prefixText: 'Rp '),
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

/// Tagihan Rutin + Upcoming Cashflow Timeline (gabungan jatuh tempo tagihan & deadline rencana).
class _TagihanTab extends ConsumerWidget {
  const _TagihanTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listAsync = ref.watch(allRecurringProvider);
    final plans = ref.watch(plansProvider).valueOrNull ?? <PlanAllocation>[];
    final secondary = AppTheme.secondaryText(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Bangun Upcoming Cashflow Timeline 30 hari ke depan
    final recurringList = listAsync.valueOrNull ?? <RecurringTransaction>[];
    final timeline = <({String title, DateTime date, double amount, bool isPlan, bool isIncome})>[];
    for (final r in recurringList.where((x) => x.isActive)) {
      final d = r.dayOfMonth.clamp(1, 28);
      var due = DateTime(now.year, now.month, d);
      if (due.isBefore(today)) {
        due = DateTime(now.year, now.month + 1, d);
      }
      if (due.difference(today).inDays <= 30) {
        timeline.add((
          title: r.name,
          date: due,
          amount: r.amount,
          isPlan: false,
          isIncome: r.type == TransactionTypes.income,
        ));
      }
    }
    for (final p in plans.where((x) => x.status == PlanStatus.active)) {
      final diff = p.deadline.difference(today).inDays;
      if (diff >= 0 && diff <= 30) {
        timeline.add((
          title: 'Deadline: ${p.name}',
          date: p.deadline,
          amount: (p.targetAmount - p.currentAmount).clamp(0, double.infinity),
          isPlan: true,
          isIncome: false,
        ));
      }
    }
    timeline.sort((a, b) => a.date.compareTo(b.date));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (timeline.isNotEmpty) ...[
          const SectionHeader(title: 'Jadwal Arus Kas (30 Hari Ke Depan)'),
          const SizedBox(height: 10),
          ObsidianCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < timeline.length; i++) ...[
                  if (i > 0) const Divider(indent: 62),
                  ListTile(
                    dense: true,
                    leading: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: (timeline[i].isIncome
                                ? AppTheme.emerald
                                : timeline[i].isPlan
                                    ? AppTheme.amber
                                    : AppTheme.rose)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${timeline[i].date.day}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: timeline[i].isIncome
                              ? AppTheme.emerald
                              : timeline[i].isPlan
                                  ? AppTheme.amber
                                  : AppTheme.rose,
                        ),
                      ),
                    ),
                    title: Text(
                      timeline[i].title,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      date_util.formatDate(timeline[i].date),
                      style: TextStyle(fontSize: 11, color: secondary),
                    ),
                    trailing: Text(
                      formatCurrency(timeline[i].amount),
                      style: AppTheme.moneyStyle(
                        context,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: timeline[i].isIncome ? AppTheme.emerald : AppTheme.primaryText(context),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        Row(
          children: [
            const Text('Daftar Tagihan & Rutin',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const Spacer(),
            FilledButton.icon(
              onPressed: () => context.push('/recurring/new'),
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('Tambah', style: TextStyle(fontSize: 12)),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        listAsync.when(
          data: (list) {
            if (list.isEmpty) {
              return ObsidianCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(Icons.receipt_long_outlined, size: 32, color: secondary),
                    const SizedBox(height: 8),
                    const Text('Belum ada tagihan rutin',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    const SizedBox(height: 4),
                    Text(
                      'Tambahkan listrik, internet, kos, atau gaji agar True Safe-to-Spend otomatis melindunginya.',
                      style: TextStyle(fontSize: 12, color: secondary),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              );
            }
            return Column(
              children: list.map((r) => _RecurringInlineCard(r: r)).toList(),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('Error: $e'),
        ),
      ],
    );
  }
}

class _RecurringInlineCard extends ConsumerWidget {
  const _RecurringInlineCard({required this.r});
  final RecurringTransaction r;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isIncome = r.type == TransactionTypes.income;
    final secondary = AppTheme.secondaryText(context);
    return ObsidianCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: (isIncome ? AppTheme.emerald : AppTheme.amber).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isIncome ? Icons.arrow_downward_rounded : Icons.receipt_long_rounded,
              size: 19,
              color: isIncome ? AppTheme.emerald : AppTheme.amber,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                Text(
                  '${TransactionTypes.label(r.type)} • Tgl ${r.dayOfMonth} • ${r.isActive ? 'Aktif' : 'Nonaktif'}',
                  style: TextStyle(fontSize: 11, color: secondary),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatCurrency(r.amount),
                style: AppTheme.moneyStyle(
                  context,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: isIncome ? AppTheme.emerald : AppTheme.primaryText(context),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    onTap: () => context.push('/recurring/${r.id}/edit'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Text('Edit',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700, color: secondary)),
                    ),
                  ),
                  InkWell(
                    onTap: () => _delete(context, ref),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Text('Hapus',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.rose)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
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
  }
}

class _KalkulatorTab extends ConsumerStatefulWidget {
  const _KalkulatorTab();
  @override
  ConsumerState<_KalkulatorTab> createState() => _KalkulatorTabState();
}

class _KalkulatorTabState extends ConsumerState<_KalkulatorTab> {
  final _ctrl = TextEditingController();
  double get _monthly => evaluateAmountExpression(_ctrl.text);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = ref.watch(financialSummaryProvider).valueOrNull?.totalBalance ?? 0.0;
    final secondary = AppTheme.secondaryText(context);

    return ObsidianCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Simulasi Dana Darurat',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Hitung target dana darurat ideal berdasarkan pengeluaran bulanan Anda.',
            style: TextStyle(fontSize: 12, color: secondary),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _ctrl,
            decoration: const InputDecoration(
              labelText: 'Pengeluaran Bulanan',
              prefixText: 'Rp ',
            ),
            keyboardType: TextInputType.number,
            inputFormatters: [ThousandsFormatter()],
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          if (_monthly > 0) ...[
            _CalcRow(label: '3× (Dasar)', value: _monthly * 3, color: AppTheme.emerald, total: total),
            _CalcRow(label: '6× (Aman)', value: _monthly * 6, color: AppTheme.sky, total: total),
            _CalcRow(label: '12× (Keluarga)', value: _monthly * 12, color: AppTheme.amber, total: total),
          ] else
            Text(
              'Masukkan estimasi pengeluaran bulanan untuk melihat progres dana darurat Anda.',
              style: TextStyle(fontSize: 12, color: secondary),
            ),
        ],
      ),
    );
  }
}

class _CalcRow extends StatelessWidget {
  const _CalcRow({
    required this.label,
    required this.value,
    required this.color,
    required this.total,
  });
  final String label;
  final double value;
  final Color color;
  final double total;

  @override
  Widget build(BuildContext context) {
    final pct = value > 0 ? (total / value).clamp(0.0, 1.0).toDouble() : 0.0;
    final done = total >= value;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.subtleFill(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: color)),
              Text(
                formatCurrency(value),
                style: AppTheme.moneyStyle(context, fontSize: 13, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 7,
              backgroundColor: AppTheme.surfaceCard(context),
              valueColor: AlwaysStoppedAnimation(done ? AppTheme.emerald : color),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            done
                ? 'Tercapai ✓ Total kekayaan ${formatCurrency(total)}'
                : 'Kekurangan ${formatCurrency(value - total)}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: done ? AppTheme.emerald : AppTheme.secondaryText(context),
            ),
          ),
        ],
      ),
    );
  }
}
