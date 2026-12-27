import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/app_alert.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:fintrack/features/plans/widgets/plan_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class PlanDetailScreen extends ConsumerWidget {
  const PlanDetailScreen({super.key, required this.planId});

  final String planId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plansAsync = ref.watch(plansProvider);
    final accounts = ref.watch(allAccountsProvider).valueOrNull ?? <Account>[];
    final lockedIds = ref.watch(lockedPlanIdsProvider).valueOrNull ?? <String>{};
    final metaMap = ref.watch(planVisualMetaProvider).valueOrNull ?? {};
    final accountsById = {for (final a in accounts) a.id: a};

    return plansAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('Error: $e'))),
      data: (plans) {
        final plan = plans.where((p) => p.id == planId).firstOrNull;
        if (plan == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Kantong')),
            body: const Center(child: Text('Rencana tidak ditemukan')),
          );
        }

        final isCompleted = plan.status == PlanStatus.completed;
        final isCancelled = plan.status == PlanStatus.cancelled;
        final isFunded = plan.status == PlanStatus.funded;
        final isLocked = lockedIds.contains(plan.id);
        final meta = metaMap[plan.id];
        final accent = Color(meta?.color ?? 0xFF059669);
        final iconName = meta?.icon ?? 'savings';

        final service = ref.read(planServiceProvider);
        final monthly = (isCompleted || isCancelled)
            ? null
            : service.recommendedMonthlySaving(
                plan.targetAmount,
                plan.currentAmount,
                plan.deadline,
              );
        final weekly = (isCompleted || isCancelled)
            ? null
            : service.recommendedWeeklySaving(
                plan.targetAmount,
                plan.currentAmount,
                plan.deadline,
              );
        final remaining = date_util.getDaysRemaining(plan.deadline);
        final progress = isCompleted
            ? 1.0
            : (plan.targetAmount > 0
                ? (plan.currentAmount / plan.targetAmount).clamp(0.0, 1.0).toDouble()
                : 0.0);
        final secondary = AppTheme.secondaryText(context);

        return Scaffold(
          appBar: AppBar(
            title: Text(plan.name),
            actions: [
              if (!isCompleted && !isCancelled)
                IconButton(
                  icon: const Icon(LucideIcons.pencil, size: 19),
                  tooltip: 'Edit rencana',
                  onPressed: () => context.push('/plans/${plan.id}/edit'),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              ObsidianCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Center(
                        child: CategoryIconView(
                          iconName: iconName,
                          color: accent,
                          size: 26,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      isCompleted
                          ? 'Target ${formatCurrency(plan.targetAmount)} Tercapai'
                          : formatCurrency(plan.currentAmount),
                      style: AppTheme.moneyStyle(context, fontSize: 26, fontWeight: FontWeight.w800),
                      textAlign: TextAlign.center,
                    ),
                    if (!isCompleted)
                      Text(
                        'dari target ${formatCurrency(plan.targetAmount)} (${(progress * 100).round()}%)',
                        style: TextStyle(fontSize: 13, color: secondary),
                      ),
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 8,
                        backgroundColor: AppTheme.subtleFill(context),
                        valueColor: AlwaysStoppedAnimation(
                          isCompleted || isFunded ? AppTheme.emerald : accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${PlanStatus.label(plan.status)} • ${isCompleted ? 'Selesai' : isCancelled ? 'Dibatalkan' : remaining.label}',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: secondary),
                    ),
                    if (plan.note.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        plan.note,
                        style: TextStyle(fontSize: 12, color: secondary),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (monthly != null && monthly > 0) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppTheme.subtleFill(context),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Rekomendasi setor: ${formatCurrency(monthly)}/bln atau ${formatCurrency(weekly ?? 0)}/mgg',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.emerald,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!isCompleted && !isCancelled) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => showPlanModal(
                          context,
                          ref,
                          mode: PlanModalMode.deposit,
                          plan: plan,
                        ),
                        icon: const Icon(LucideIcons.plus, size: 18),
                        label: const Text('Setor Dana'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: plan.currentAmount > 0
                            ? () => showPlanModal(
                                  context,
                                  ref,
                                  mode: PlanModalMode.withdraw,
                                  plan: plan,
                                )
                            : null,
                        icon: Icon(isLocked ? LucideIcons.lock : LucideIcons.arrowDownLeft, size: 17),
                        label: const Text('Tarik'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Lock Pot & Cancel Plan controls
                ObsidianCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: Icon(
                          isLocked ? LucideIcons.lock : LucideIcons.lockOpen,
                          color: isLocked ? AppTheme.amber : secondary,
                          size: 20,
                        ),
                        title: const Text(
                          'Kunci Kantong (Anti Impulsif)',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text(
                          'Wajib verifikasi PIN / konfirmasi ekstra saat menarik dana',
                          style: TextStyle(fontSize: 11),
                        ),
                        value: isLocked,
                        activeThumbColor: AppTheme.amber,
                        onChanged: (v) async {
                          HapticFeedback.selectionClick();
                          await ref.read(planServiceProvider).setPlanLocked(plan.id, v);
                          invalidateFinancialData(ref);
                        },
                      ),
                      const Divider(indent: 64),
                      ListTile(
                        leading: const Icon(LucideIcons.x, color: AppTheme.rose, size: 20),
                        title: const Text(
                          'Batalkan Rencana Ini',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.rose,
                          ),
                        ),
                        subtitle: const Text(
                          'Tutup rencana & kembalikan seluruh dana terkunci ke Saldo Bebas',
                          style: TextStyle(fontSize: 11),
                        ),
                        onTap: () => _cancelPlan(context, ref, plan),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              const SectionHeader(title: 'Sumber Alokasi Aktif'),
              const SizedBox(height: 10),
              FutureBuilder<List<PlanAllocationSource>>(
                future: ref.read(databaseProvider).getPlanSources(plan.id),
                builder: (context, sourcesSnapshot) {
                  final sources = sourcesSnapshot.data ?? [];
                  if (sources.isEmpty) {
                    return ObsidianCard(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        isCompleted
                            ? 'Seluruh dana telah dicairkan menjadi pengeluaran.'
                            : isCancelled
                                ? 'Rencana dibatalkan; seluruh dana sudah kembali ke Saldo Bebas.'
                                : 'Belum ada alokasi dana pada kantong ini.',
                        style: TextStyle(fontSize: 12, color: secondary),
                      ),
                    );
                  }
                  return ObsidianCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        for (var i = 0; i < sources.length; i++) ...[
                          if (i > 0) const Divider(indent: 16, endIndent: 16),
                          ListTile(
                            title: Text(
                              accountsById[sources[i].accountId]?.name ?? sources[i].accountId,
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                            ),
                            subtitle: Text(
                              date_util.formatDate(sources[i].allocatedAt),
                              style: TextStyle(fontSize: 11, color: secondary),
                            ),
                            trailing: Text(
                              formatCurrency(sources[i].amount),
                              style: AppTheme.moneyStyle(
                                context,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _cancelPlan(
    BuildContext context,
    WidgetRef ref,
    PlanAllocation plan,
  ) async {
    final ok = await showConfirmAlert(
      context,
      title: 'Batalkan Rencana?',
      message:
          'Rencana "${plan.name}" akan ditandai Dibatalkan dan dana ${formatCurrency(plan.currentAmount)} akan otomatis dikembalikan ke Saldo Bebas (Safe-to-Spend).',
      confirmText: 'Ya, Batalkan',
      confirmColor: AppTheme.rose,
    );
    if (!ok) return;

    try {
      await ref.read(planServiceProvider).cancelPlan(plan.id);
      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rencana dibatalkan & dana kembali ke Saldo Bebas')),
        );
        context.pop();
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
