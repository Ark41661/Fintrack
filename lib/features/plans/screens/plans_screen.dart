import 'package:drift/drift.dart' show Value;
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/features/plans/widgets/plan_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

enum _PlanTab { alokasi, anggaran, tagihan, kalkulator }

class PlansScreen extends ConsumerStatefulWidget {
  const PlansScreen({super.key});
  @override
  ConsumerState<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends ConsumerState<PlansScreen> {
  _PlanTab _tab = _PlanTab.alokasi;
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      appBar: AppBar(
        backgroundColor: AppTheme.bgSlate,
        title: const Text('Rencana', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          if (_tab == _PlanTab.alokasi) IconButton(icon: const Icon(Icons.add_rounded), onPressed: () => showPlanModal(context, ref, mode: PlanModalMode.create)),
          if (_tab == _PlanTab.anggaran) IconButton(icon: const Icon(Icons.add_rounded), onPressed: () => context.push('/budgets/new')),
          if (_tab == _PlanTab.tagihan) IconButton(icon: const Icon(Icons.add_rounded), onPressed: () => context.push('/recurring/new')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          _ModeSwitcher(selected: _tab, onSelect: (t) => setState(() => _tab = t)),
          const SizedBox(height: 16),
          if (_tab == _PlanTab.alokasi) _AlokasiTab(filter: _filter, onFilter: (v) => setState(() => _filter = v)),
          if (_tab == _PlanTab.anggaran) const _AnggaranTab(),
          if (_tab == _PlanTab.tagihan) const _TagihanTab(),
          if (_tab == _PlanTab.kalkulator) const _KalkulatorTab(),
        ],
      ),
    );
  }
}

class _ModeSwitcher extends StatelessWidget {
  const _ModeSwitcher({required this.selected, required this.onSelect});
  final _PlanTab selected;
  final ValueChanged<_PlanTab> onSelect;
  @override
  Widget build(BuildContext context) {
    final items = [
      (_PlanTab.alokasi, 'Alokasi Dana', Icons.flag_outlined, AppTheme.royalBlue, AppTheme.royalBlueSoftBg),
      (_PlanTab.anggaran, 'Anggaran Kategori', Icons.pie_chart_outline, AppTheme.emerald, AppTheme.emeraldBg),
      (_PlanTab.tagihan, 'Tagihan', Icons.receipt_long_outlined, AppTheme.amber, AppTheme.amberBg),
      (_PlanTab.kalkulator, 'Kalkulator Dana', Icons.calculate_outlined, const Color(0xFF4F46E5), const Color(0xFFEEF2FF)),
    ];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 1.6),
      itemCount: items.length,
      itemBuilder: (c, i) {
        final (tab, label, icon, col, bg) = items[i];
        final active = tab == selected;
        return InkWell(
          onTap: () => onSelect(tab),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: active ? col : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: active ? col : AppTheme.borderSlate),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 4))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: active ? Colors.white.withValues(alpha: 0.20) : bg, borderRadius: BorderRadius.circular(10)), child: Icon(icon, size: 18, color: active ? Colors.white : col)),
              const Spacer(),
              Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: active ? Colors.white : AppTheme.textSlate900)),
              const SizedBox(height: 2),
              Text(active ? 'Aktif' : 'Kelola', style: TextStyle(fontSize: 10, color: active ? Colors.white.withValues(alpha: 0.85) : AppTheme.textSlate500)),
            ]),
          ),
        );
      },
    );
  }
}

// ---------- Alokasi ----------
class _AlokasiTab extends ConsumerWidget {
  const _AlokasiTab({required this.filter, required this.onFilter});
  final String filter;
  final ValueChanged<String> onFilter;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plansAsync = ref.watch(plansProvider);
    final visible = ref.watch(balanceVisibleProvider);
    return plansAsync.when(
      data: (plans) {
        if (plans.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: AppTheme.borderSlate)),
            child: Column(children: [
              const Icon(Icons.flag_outlined, size: 32, color: Color(0xFF94A3B8)),
              const SizedBox(height: 10),
              const Text('Belum ada rencana alokasi', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text('Kunci dana tabungan agar tidak terpakai belanja harian.', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500), textAlign: TextAlign.center),
              const SizedBox(height: 14),
              FilledButton.icon(onPressed: () => showPlanModal(context, ref, mode: PlanModalMode.create), icon: const Icon(Icons.add), label: const Text('Buat Rencana')),
            ]),
          );
        }
        final totalTarget = plans.fold<double>(0, (s, p) => s + p.targetAmount);
        final totalCurrent = plans.fold<double>(0, (s, p) => s + p.currentAmount);
        final overall = totalTarget > 0 ? (totalCurrent / totalTarget).clamp(0, 1).toDouble() : 0.0;
        final active = plans.where((p) => p.status == PlanStatus.active || p.status == PlanStatus.overdue || p.status == PlanStatus.funded).toList();
        final completed = plans.where((p) => p.status == PlanStatus.completed).toList();
        final shown = filter == 'active' ? active : filter == 'completed' ? completed : plans;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.borderSlate)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [Icon(Icons.pie_chart_outline, size: 16, color: AppTheme.royalBlue), SizedBox(width: 6), Text('Progress Keseluruhan', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12))]),
              const SizedBox(height: 12),
              ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(value: overall, minHeight: 10, backgroundColor: AppTheme.bgSlate, valueColor: const AlwaysStoppedAnimation(AppTheme.royalBlue))),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(visible ? '${formatCurrency(totalCurrent)} / ${formatCurrency(totalTarget)}' : '•••• / ••••', style: const TextStyle(fontFamily: 'monospace', fontSize: 11, fontWeight: FontWeight.w700)),
                Text('${(overall * 100).toStringAsFixed(0)}%', style: const TextStyle(fontWeight: FontWeight.w800, color: AppTheme.royalBlue, fontSize: 11)),
              ]),
            ]),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              ChoiceChip(label: Text('Semua (${plans.length})'), selected: filter == 'all', onSelected: (_) => onFilter('all'), selectedColor: AppTheme.royalBlue, labelStyle: TextStyle(color: filter == 'all' ? Colors.white : AppTheme.textSlate600, fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              ChoiceChip(label: Text('Berjalan (${active.length})'), selected: filter == 'active', onSelected: (_) => onFilter('active'), selectedColor: AppTheme.royalBlue, labelStyle: TextStyle(color: filter == 'active' ? Colors.white : AppTheme.textSlate600, fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              ChoiceChip(label: Text('Tercapai (${completed.length})'), selected: filter == 'completed', onSelected: (_) => onFilter('completed'), selectedColor: AppTheme.emerald, labelStyle: TextStyle(color: filter == 'completed' ? Colors.white : AppTheme.textSlate600, fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
          ),
          const SizedBox(height: 12),
          if (shown.isEmpty) Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.borderSlate)), child: const Center(child: Text('Tidak ada rencana di kategori ini', style: TextStyle(color: AppTheme.textSlate500, fontSize: 12)))),
          for (final plan in shown) _PlanCard(plan: plan, visible: visible),
        ]);
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error $e')),
    );
  }
}

class _PlanCard extends ConsumerWidget {
  const _PlanCard({required this.plan, required this.visible});
  final dynamic plan;
  final bool visible;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pct = plan.targetAmount > 0 ? (plan.currentAmount / plan.targetAmount).clamp(0, 1).toDouble() : 0.0;
    final days = date_util.daysUntil(plan.deadline);
    final overdue = days < 0;
    final funded = pct >= 1.0;
    final completed = plan.status == PlanStatus.completed;
    return InkWell(
      onTap: () => context.push('/plans/${plan.id}'),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: completed ? AppTheme.emerald : funded ? AppTheme.emerald : AppTheme.borderSlate)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(plan.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: overdue ? AppTheme.roseBg : completed ? AppTheme.emeraldBg : funded ? AppTheme.emeraldBg : AppTheme.royalBlueSoftBg, borderRadius: BorderRadius.circular(20)), child: Text(overdue ? 'Terlewat ${-days} hari' : completed ? 'Selesai ✓' : funded ? 'Tercapai 🎉' : '$days hari lagi', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: overdue ? AppTheme.roseText : completed ? AppTheme.emeraldText : funded ? AppTheme.emeraldText : AppTheme.royalBlue))),
          ]),
          const SizedBox(height: 8),
          ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: pct, minHeight: 8, backgroundColor: AppTheme.bgSlate, valueColor: AlwaysStoppedAnimation(overdue ? AppTheme.rose : completed ? AppTheme.emerald : funded ? AppTheme.emerald : AppTheme.royalBlue))),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(visible ? '${formatCurrency(plan.currentAmount)} / ${formatCurrency(plan.targetAmount)}' : '•••• / ••••', style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: AppTheme.textSlate500)),
            Text('${(pct * 100).toStringAsFixed(0)}%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: () => showPlanModal(context, ref, mode: PlanModalMode.deposit, plan: plan), icon: const Icon(Icons.add, size: 14), label: const Text('Setor', style: TextStyle(fontSize: 12)))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(onPressed: () => showPlanModal(context, ref, mode: PlanModalMode.withdraw, plan: plan), icon: const Icon(Icons.arrow_upward, size: 14), label: const Text('Tarik', style: TextStyle(fontSize: 12)))),
            const SizedBox(width: 8),
            if (completed)
              Expanded(child: TextButton(onPressed: () => context.push('/plans/${plan.id}'), child: const Text('Detail', style: TextStyle(fontSize: 12))))
            else if (funded)
              Expanded(child: FilledButton.icon(
                onPressed: () => _complete(context, ref),
                icon: const Icon(Icons.check_circle, size: 14),
                label: const Text('Selesai', style: TextStyle(fontSize: 12)),
                style: FilledButton.styleFrom(backgroundColor: AppTheme.emerald, foregroundColor: Colors.white),
              ))
            else
              Expanded(child: TextButton(onPressed: () => context.push('/plans/${plan.id}'), child: const Text('Detail', style: TextStyle(fontSize: 12)))),
          ]),
        ]),
      ),
    );
  }

  Future<void> _complete(BuildContext context, WidgetRef ref) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Selesaikan Rencana?'),
        content: Text('Rencana "${plan.name}" akan ditandai selesai dan dana akan dicairkan otomatis dari rekening sumber.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.emerald),
            child: const Text('Ya, Selesaikan'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await ref.read(planServiceProvider).completePlan(plan.id);
      ref.invalidate(plansProvider);
      ref.invalidate(financialSummaryProvider);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Rencana diselesaikan 🎉 Dana dicairkan otomatis')));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e'), backgroundColor: AppTheme.rose));
    }
  }
}

// ---------- Anggaran (Budget) ----------
class _AnggaranTab extends ConsumerWidget {
  const _AnggaranTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final budgetsAsync = ref.watch(budgetsProvider(now));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Text('Anggaran Kategori', style: TextStyle(fontWeight: FontWeight.w800)),
        const Spacer(),
        FilledButton.icon(onPressed: () => context.push('/budgets/new'), icon: const Icon(Icons.add, size: 16), label: const Text('Tambah', style: TextStyle(fontSize: 12)), style: FilledButton.styleFrom(backgroundColor: AppTheme.emerald, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8))),
      ]),
      const SizedBox(height: 12),
      budgetsAsync.when(
        data: (budgets) {
          if (budgets.isEmpty) {
            return Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.borderSlate)), child: Column(children: [const Icon(Icons.pie_chart_outline, size: 28, color: Color(0xFF94A3B8)), const SizedBox(height: 8), const Text('Belum ada budget', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)), const SizedBox(height: 4), const Text('Atur batas per kategori agar tidak jebol.', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500), textAlign: TextAlign.center), const SizedBox(height: 12), OutlinedButton(onPressed: () => context.push('/budgets/new'), child: const Text('Tambah Budget'))]));
          }
          return Column(children: budgets.map((b) => _BudgetInlineCard(budget: b)).toList());
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Text('Error $e'),
      ),
      const SizedBox(height: 8),
      TextButton(onPressed: () => context.push('/budgets'), child: const Row(mainAxisSize: MainAxisSize.min, children: [Text('Kelola lengkap →', style: TextStyle(fontSize: 11)), Icon(Icons.chevron_right, size: 14)])),
    ]);
  }
}

class _BudgetInlineCard extends ConsumerWidget {
  const _BudgetInlineCard({required this.budget});
  final Budget budget;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder(
      future: Future.wait([ref.read(databaseProvider).getCategoryById(budget.categoryId), ref.read(balanceCalculatorProvider).getCategorySpending(budget.categoryId, budget.month, budget.year)]),
      builder: (c, snap) {
        if (!snap.hasData) return const SizedBox(height: 60, child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
        final cat = snap.data![0] as Category?;
        final spent = snap.data![1] as double;
        final pct = budget.amount > 0 ? spent / budget.amount : 0;
        Color col;
        if (pct <= 0.70) col = AppTheme.emerald;
        else if (pct <= 0.89) col = const Color(0xFFF59E0B);
        else if (pct <= 1.0) col = const Color(0xFFFB923C);
        else col = AppTheme.rose;
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.borderSlate)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: Text(cat?.name ?? 'Kategori', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))), Text('${(pct * 100).toStringAsFixed(0)}%', style: TextStyle(fontWeight: FontWeight.w800, color: col, fontFamily: 'monospace'))]),
            const SizedBox(height: 6),
            ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: pct.clamp(0, 1).toDouble(), minHeight: 8, backgroundColor: AppTheme.bgSlate, valueColor: AlwaysStoppedAnimation(col))),
            const SizedBox(height: 6),
            Text('${formatCurrency(spent)} / ${formatCurrency(budget.amount)}', style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: AppTheme.textSlate500)),
            const SizedBox(height: 8),
            Row(children: [
              OutlinedButton(onPressed: () => _edit(context, ref), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), minimumSize: Size.zero), child: const Text('Edit', style: TextStyle(fontSize: 12))),
              const SizedBox(width: 8),
              FilledButton(onPressed: () => _delete(context, ref), style: FilledButton.styleFrom(backgroundColor: AppTheme.roseBg, foregroundColor: AppTheme.rose, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), minimumSize: Size.zero, elevation: 0), child: const Text('Hapus', style: TextStyle(fontSize: 12))),
            ]),
          ]),
        );
      },
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Hapus budget?'), content: const Text('Budget bulan ini akan dihapus.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')), FilledButton(onPressed: () => Navigator.pop(ctx, true), style: FilledButton.styleFrom(backgroundColor: AppTheme.rose), child: const Text('Hapus'))]));
    if (ok != true) return;
    await ref.read(databaseProvider).deleteBudget(budget.id);
    ref.invalidate(budgetsProvider(DateTime(budget.year, budget.month)));
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Budget dihapus')));
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController(text: formatRupiahNoSymbol(budget.amount));
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Edit Budget'), content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Batas', prefixText: 'Rp '), keyboardType: TextInputType.number, inputFormatters: [ThousandsFormatter()]), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan'))]));
    if (ok != true) return;
    final amt = double.tryParse(ctrl.text.replaceAll('.', '').trim()) ?? 0;
    if (amt <= 0) return;
    await ref.read(databaseProvider).upsertBudget(BudgetsCompanion.insert(id: budget.id, categoryId: budget.categoryId, amount: amt, month: budget.month, year: budget.year));
    ref.invalidate(budgetsProvider(DateTime(budget.year, budget.month)));
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Budget diperbarui')));
  }
}

// ---------- Tagihan ----------
class _TagihanTab extends ConsumerWidget {
  const _TagihanTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listAsync = ref.watch(recurringProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [const Text('Tagihan Rutin', style: TextStyle(fontWeight: FontWeight.w800)), const Spacer(), FilledButton.icon(onPressed: () => context.push('/recurring/new'), icon: const Icon(Icons.add, size: 16), label: const Text('Tambah', style: TextStyle(fontSize: 12)), style: FilledButton.styleFrom(backgroundColor: AppTheme.amber, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)))]),
      const SizedBox(height: 12),
      listAsync.when(
        data: (list) {
          if (list.isEmpty) {
            return Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.borderSlate)), child: Column(children: [const Icon(Icons.receipt_long_outlined, size: 28, color: Color(0xFF94A3B8)), const SizedBox(height: 8), const Text('Belum ada tagihan rutin', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)), const SizedBox(height: 4), const Text('Tambahkan listrik, internet, cicilan.', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500)), const SizedBox(height: 12), OutlinedButton(onPressed: () => context.push('/recurring/new'), child: const Text('Tambah Tagihan'))]));
          }
          return Column(children: list.map((r) => _RecurringInlineCard(r: r)).toList());
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Text('Error $e'),
      ),
      const SizedBox(height: 8),
      TextButton(onPressed: () => context.push('/recurring'), child: const Row(mainAxisSize: MainAxisSize.min, children: [Text('Kelola lengkap →', style: TextStyle(fontSize: 11)), Icon(Icons.chevron_right, size: 14)])),
    ]);
  }
}

class _RecurringInlineCard extends ConsumerWidget {
  const _RecurringInlineCard({required this.r});
  final RecurringTransaction r;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.borderSlate)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))), Text(formatCurrency(r.amount), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, color: AppTheme.royalBlue))]),
        const SizedBox(height: 4),
        Text('Tiap tgl ${r.dayOfMonth} • ${r.isActive ? 'Aktif' : 'Nonaktif'}', style: const TextStyle(fontSize: 11, color: AppTheme.textSlate500)),
        const SizedBox(height: 8),
        Row(children: [
          OutlinedButton(onPressed: () => context.push('/recurring/${r.id}/edit'), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), minimumSize: Size.zero), child: const Text('Edit', style: TextStyle(fontSize: 12))),
          const SizedBox(width: 8),
          FilledButton(onPressed: () => _delete(context, ref), style: FilledButton.styleFrom(backgroundColor: AppTheme.roseBg, foregroundColor: AppTheme.rose, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), minimumSize: Size.zero, elevation: 0), child: const Text('Hapus', style: TextStyle(fontSize: 12))),
        ]),
      ]),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Hapus tagihan?'), content: Text('"${r.name}" akan dihapus.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')), FilledButton(onPressed: () => Navigator.pop(ctx, true), style: FilledButton.styleFrom(backgroundColor: AppTheme.rose), child: const Text('Hapus'))]));
    if (ok != true) return;
    await ref.read(databaseProvider).deleteRecurring(r.id);
    ref.invalidate(recurringProvider);
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tagihan dihapus')));
  }
}

// ---------- Kalkulator ----------
class _KalkulatorTab extends ConsumerStatefulWidget {
  const _KalkulatorTab();
  @override
  ConsumerState<_KalkulatorTab> createState() => _KalkulatorTabState();
}

class _KalkulatorTabState extends ConsumerState<_KalkulatorTab> {
  final _ctrl = TextEditingController();
  double get _monthly => double.tryParse(_ctrl.text.replaceAll('.', '').trim()) ?? 0;
  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(financialSummaryProvider);
    final total = summaryAsync.maybeWhen(data: (s) => s.totalBalance, orElse: () => 0.0);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.borderSlate)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [Icon(Icons.calculate_outlined, size: 16, color: Color(0xFF4F46E5)), SizedBox(width: 6), Text('Kalkulator Dana Darurat', style: TextStyle(fontWeight: FontWeight.w800))]),
        const SizedBox(height: 4),
        const Text('Hitung target dana darurat berdasarkan pengeluaran bulanan.', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500)),
        const SizedBox(height: 14),
        TextField(controller: _ctrl, decoration: const InputDecoration(labelText: 'Pengeluaran bulanan', prefixText: 'Rp '), keyboardType: TextInputType.number, inputFormatters: [ThousandsFormatter()], onChanged: (_) => setState(() {})),
        const SizedBox(height: 14),
        if (_monthly > 0) ...[
          _CalcRow(label: '3× (pemula)', value: _monthly * 3, color: AppTheme.emerald, total: total),
          _CalcRow(label: '6× (aman)', value: _monthly * 6, color: AppTheme.royalBlue, total: total),
          _CalcRow(label: '12× (ideal)', value: _monthly * 12, color: const Color(0xFF4F46E5), total: total),
        ] else
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: AppTheme.bgSlate, borderRadius: BorderRadius.circular(12)), child: const Row(children: [Icon(Icons.info_outline, size: 14, color: AppTheme.textSlate500), SizedBox(width: 8), Expanded(child: Text('Masukkan pengeluaran untuk lihat target.', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500)))])),
      ]),
    );
  }
}

class _CalcRow extends StatelessWidget {
  const _CalcRow({required this.label, required this.value, required this.color, required this.total});
  final String label; final double value; final Color color; final double total;
  @override
  Widget build(BuildContext context) {
    final pct = value > 0 ? (total / value).clamp(0, 1).toDouble() : 0.0;
    final done = total >= value;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withValues(alpha: 0.20))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: color)), Text(formatCurrency(value), style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w900, color: color))]),
        const SizedBox(height: 6),
        ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: pct, minHeight: 8, backgroundColor: Colors.white, valueColor: AlwaysStoppedAnimation(done ? AppTheme.emerald : color))),
        const SizedBox(height: 4),
        Text(done ? 'Tercapai 🎉 ${formatCurrency(total)}' : 'Kekurangan ${formatCurrency(value - total)}', style: TextStyle(fontSize: 11, color: done ? AppTheme.emerald : AppTheme.textSlate500)),
      ]),
    );
  }
}
