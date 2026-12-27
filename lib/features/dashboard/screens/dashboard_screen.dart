import 'dart:io';

import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';
import 'package:fintrack/core/domain/services/insight_engine.dart';
import 'package:fintrack/core/domain/services/native_bridge_service.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:fintrack/features/recurring/widgets/recurring_banner.dart';
import 'package:fintrack/features/shell/main_shell.dart';
import 'package:fintrack/features/transactions/widgets/salary_sorter_modal.dart';
import 'package:fintrack/features/transactions/widgets/transaction_detail_modal.dart';
import 'package:fintrack/features/transactions/widgets/transaction_modal.dart';
import 'package:fintrack/features/transactions/widgets/transfer_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(financialSummaryProvider);
    final accountsAsync = ref.watch(allAccountsProvider);
    final txsAsync = ref.watch(transactionsProvider);
    final visible = ref.watch(balanceVisibleProvider);
    final profileAsync = ref.watch(profileNameProvider);
    final onboardingDone = ref.watch(onboardingDoneProvider).valueOrNull ?? true;
    final hasAccounts =
        (accountsAsync.valueOrNull ?? <Account>[]).where((a) => a.isActive).isNotEmpty;

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      body: RefreshIndicator(
        onRefresh: () async {
          HapticFeedback.lightImpact();
          invalidateFinancialData(ref);
        },
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: _TopBar(profileAsync: profileAsync, visible: visible),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 108),
              sliver: SliverList.list(
                children: [
                  if (!hasAccounts && !onboardingDone) ...[
                    const _OnboardingPromptCard(),
                    const SizedBox(height: 14),
                  ],
                  summaryAsync.when(
                    data: (s) => _ObsidianHeroCard(
                      summary: s,
                      visible: visible,
                      activeAccountsCount: (accountsAsync.valueOrNull ?? <Account>[])
                          .where((a) => a.isActive)
                          .length,
                    ),
                    loading: () => const SizedBox(
                      height: 220,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (e, _) => ObsidianCard(
                      child: Text(
                        'Gagal memuat ringkasan: $e',
                        style: const TextStyle(color: AppTheme.rose),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _QuickActionsStrip(),
                  const SizedBox(height: 16),
                  const _CapturedDraftsInboxCard(),
                  const _DailyCheckInBanner(),
                  const RecurringBanner(),
                  const _CompactInsightBanner(),
                  const _PocketsCarousel(),
                  const SizedBox(height: 18),
                  _RecentTransactionsSection(visible: visible, txsAsync: txsAsync),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.profileAsync, required this.visible});
  final AsyncValue<String> profileAsync;
  final bool visible;

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'F';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final habit = ref.watch(habitStatusProvider).valueOrNull;
    final name = profile?.name ?? profileAsync.valueOrNull ?? 'Pengguna';
    final secondary = AppTheme.secondaryText(context);
    final isDark = AppTheme.isDark(context);
    final hasPhoto =
        profile?.photoPath != null && File(profile!.photoPath!).existsSync();
    final avatarBg = profile != null
        ? Color(profile.avatarColorHex)
        : (isDark ? AppTheme.emeraldBright : AppTheme.obsidian);

    return Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 10,
        left: 16,
        right: 16,
        bottom: 8,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        'Halo, $name',
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if ((habit?.currentStreak ?? 0) > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.amber.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.flame, size: 12, color: AppTheme.amber),
                            const SizedBox(width: 3),
                            Text(
                              '${habit!.currentStreak} hr',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.amber,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  date_util.formatDate(DateTime.now(), showDay: true),
                  style: TextStyle(fontSize: 12, color: secondary, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () {
              HapticFeedback.selectionClick();
              ref.read(balanceVisibleProvider.notifier).state = !visible;
            },
            tooltip: visible ? 'Sembunyikan saldo' : 'Tampilkan saldo',
            icon: Icon(
              visible ? LucideIcons.eye : LucideIcons.eyeOff,
              size: 19,
              color: secondary,
            ),
            style: IconButton.styleFrom(
              backgroundColor: AppTheme.surfaceCard(context),
              minimumSize: const Size(42, 42),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Buka Setelan dan Profil',
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                context.push('/settings');
              },
              borderRadius: BorderRadius.circular(22),
              child: Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: avatarBg,
                  shape: BoxShape.circle,
                  image: hasPhoto
                      ? DecorationImage(
                          image: FileImage(File(profile.photoPath!)),
                          fit: BoxFit.cover,
                        )
                      : null,
                ),
                child: hasPhoto
                    ? null
                    : (profile?.avatarEmoji != null
                        ? Text(profile!.avatarEmoji!, style: const TextStyle(fontSize: 19))
                        : Text(
                            _initials(name),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          )),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingPromptCard extends StatelessWidget {
  const _OnboardingPromptCard();

  @override
  Widget build(BuildContext context) {
    return ObsidianCard(
      onTap: () => context.push('/onboarding'),
      color: AppTheme.emerald.withValues(alpha: 0.12),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppTheme.emerald,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(LucideIcons.sparkles, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mulai Setup Cepat (3 Langkah)',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 2),
                Text(
                  'Atur dompet pertama & kantong rencana Anda dalam 30 detik.',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          const Icon(LucideIcons.chevronRight, color: AppTheme.emerald, size: 20),
        ],
      ),
    );
  }
}

/// Obsidian Wealth Hero Card: Fokus pada True Safe-to-Spend sebagai bintang utama.
class _ObsidianHeroCard extends ConsumerWidget {
  const _ObsidianHeroCard({
    required this.summary,
    required this.visible,
    required this.activeAccountsCount,
  });

  final FinancialSummary summary;
  final bool visible;
  final int activeAccountsCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final includeBills = ref.watch(includeUpcomingBillsProvider);
    final displayedSafe = includeBills ? summary.trueFreeCash : summary.freeCash;
    final total = summary.totalBalance;
    final allocated = summary.allocatedFunds;
    final bills = includeBills ? summary.upcomingBillsAmount : 0.0;

    final hasPositive = total > 0;
    final safePct = hasPositive
        ? (displayedSafe.clamp(0.0, total) / total * 100).round().clamp(0, 100)
        : 0;
    final planPct = hasPositive
        ? (allocated.clamp(0.0, total) / total * 100).round().clamp(0, 100 - safePct)
        : 0;
    final billPct = hasPositive
        ? (bills.clamp(0.0, total) / total * 100)
            .round()
            .clamp(0, (100 - safePct - planPct).clamp(0, 100))
        : 0;

    String mask(double v, {bool compact = false}) =>
        visible ? (compact ? formatCompactCurrency(v) : formatCurrency(v)) : '••••••••';

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0F172A), Color(0xFF131D31), Color(0xFF0B1324)],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.24),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Subtle emerald ambient glow top-right
          Positioned(
            right: -40,
            top: -40,
            child: Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppTheme.emerald.withValues(alpha: 0.22),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: displayedSafe < 0 ? AppTheme.rose : AppTheme.emeraldBright,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'SAFE-TO-SPEND',
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const Spacer(),
                    if (summary.upcomingBillsAmount > 0)
                      InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ref.read(includeUpcomingBillsProvider.notifier).state =
                              !includeBills;
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: includeBills
                                ? AppTheme.emerald.withValues(alpha: 0.20)
                                : Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: includeBills
                                  ? AppTheme.emeraldBright.withValues(alpha: 0.4)
                                  : Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                includeBills
                                    ? LucideIcons.shieldCheck
                                    : LucideIcons.shield,
                                size: 12,
                                color: includeBills
                                    ? AppTheme.emeraldBright
                                    : const Color(0xFFCBD5E1),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                includeBills ? 'Tagihan Diamankan' : 'Abaikan Tagihan',
                                style: TextStyle(
                                  color: includeBills
                                      ? AppTheme.emeraldBright
                                      : const Color(0xFFCBD5E1),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Text(
                        '$activeAccountsCount Dompet',
                        style: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: displayedSafe),
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeOutCubic,
                  builder: (context, val, _) => Text(
                    visible ? formatCurrency(val) : '••••••••',
                    style: TextStyle(
                      fontFamily: AppTheme.fontFamily,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: displayedSafe < 0 ? const Color(0xFFFDA4AF) : Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  includeBills && summary.upcomingBillsAmount > 0
                      ? 'Aman dibelanjakan setelah menyisihkan rencana & ${mask(summary.upcomingBillsAmount, compact: true)} tagihan rutin'
                      : 'Dana likuid yang aman dibelanjakan tanpa mengganggu rencana',
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 14),
                // Minimal 3-segment stacked bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    height: 7,
                    child: hasPositive
                        ? Row(
                            children: [
                              if (safePct > 0)
                                Expanded(
                                  flex: safePct,
                                  child: Container(color: AppTheme.emeraldBright),
                                ),
                              if (planPct > 0)
                                Expanded(
                                  flex: planPct,
                                  child: Container(color: AppTheme.amberBright),
                                ),
                              if (billPct > 0)
                                Expanded(
                                  flex: billPct,
                                  child: Container(color: const Color(0xFF38BDF8)),
                                ),
                              if (safePct + planPct + billPct == 0)
                                Expanded(
                                  child: Container(
                                    color: Colors.white.withValues(alpha: 0.14),
                                  ),
                                ),
                            ],
                          )
                        : Container(color: Colors.white.withValues(alpha: 0.12)),
                  ),
                ),
                const SizedBox(height: 16),
                Container(height: 1, color: Colors.white.withValues(alpha: 0.08)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _HeroFootMetric(
                        label: 'Total Kekayaan',
                        value: mask(total, compact: true),
                        valueColor: Colors.white,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 28,
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                    Expanded(
                      child: _HeroFootMetric(
                        label: 'Terkunci Rencana',
                        value: mask(allocated, compact: true),
                        valueColor: AppTheme.amberBright,
                        centered: true,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 28,
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                    Expanded(
                      child: _HeroFootMetric(
                        label: 'Keluar Bln Ini',
                        value: mask(summary.monthlyExpense, compact: true),
                        valueColor: const Color(0xFFFDA4AF),
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroFootMetric extends StatelessWidget {
  const _HeroFootMetric({
    required this.label,
    required this.value,
    required this.valueColor,
    this.centered = false,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final Color valueColor;
  final bool centered;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final alignment = centered
        ? CrossAxisAlignment.center
        : alignEnd
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start;
    return Column(
      crossAxisAlignment: alignment,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontFamily: AppTheme.fontFamily,
            fontFeatures: const [FontFeature.tabularFigures()],
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: valueColor,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _QuickActionsStrip extends ConsumerWidget {
  const _QuickActionsStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _ActionPill(
          icon: LucideIcons.arrowUpRight,
          label: 'Keluar',
          color: AppTheme.rose,
          onTap: () =>
              showTransactionModal(context, ref, initialType: TransactionTypes.expense),
        ),
        _ActionPill(
          icon: LucideIcons.arrowLeftRight,
          label: 'Transfer',
          color: AppTheme.sky,
          onTap: () => showTransferModal(context, ref),
        ),
        _ActionPill(
          icon: LucideIcons.split,
          label: 'Bagi Gaji',
          color: AppTheme.emerald,
          onTap: () => showSalarySorterModal(context, ref),
        ),
        _ActionPill(
          icon: LucideIcons.handCoins,
          label: 'Hutang',
          color: AppTheme.amber,
          onTap: () => context.push('/debts'),
        ),
      ],
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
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
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ObsidianCard(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          borderRadius: 18,
          child: Column(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CapturedDraftsInboxCard extends ConsumerWidget {
  const _CapturedDraftsInboxCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drafts =
        ref.watch(capturedDraftsProvider).valueOrNull ?? <CapturedNotificationDraft>[];
    if (drafts.isEmpty) return const SizedBox.shrink();

    final top = drafts.first;
    final secondary = AppTheme.secondaryText(context);
    final isInc = top.type == TransactionTypes.income;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ObsidianCard(
        color: AppTheme.sky.withValues(alpha: 0.10),
        padding: const EdgeInsets.all(14),
        borderRadius: 18,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.zap, size: 15, color: AppTheme.sky),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Terdeteksi dari ${top.sourceLabel}${drafts.length > 1 ? ' (+${drafts.length - 1} lainnya)' : ''}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.sky,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () async {
                    await ref.read(nativeBridgeServiceProvider).removeDraft(top.id);
                    ref.invalidate(capturedDraftsProvider);
                  },
                  child: Icon(LucideIcons.x, size: 15, color: secondary),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${top.suggestedNote} • ${isInc ? '+' : '-'}${formatCurrency(top.amount)}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      await ref.read(nativeBridgeServiceProvider).removeDraft(top.id);
                      ref.invalidate(capturedDraftsProvider);
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      minimumSize: Size.zero,
                    ),
                    child: const Text('Abaikan', style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () async {
                      await ref.read(nativeBridgeServiceProvider).removeDraft(top.id);
                      ref.invalidate(capturedDraftsProvider);
                      if (context.mounted) {
                        await openQuickActionSheet(
                          context,
                          initialSmartText: top.toSmartInputText(),
                        );
                      }
                    },
                    icon: const Icon(LucideIcons.check, size: 14),
                    label: const Text('Catat 1-Tap', style: TextStyle(fontSize: 12)),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.emerald,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      minimumSize: Size.zero,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyCheckInBanner extends ConsumerWidget {
  const _DailyCheckInBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habit = ref.watch(habitStatusProvider).valueOrNull;
    final hasAccounts =
        (ref.watch(accountsProvider).valueOrNull ?? <Account>[]).isNotEmpty;
    if (!hasAccounts || habit == null || !habit.needsCheckInToday) {
      return const SizedBox.shrink();
    }

    final secondary = AppTheme.secondaryText(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ObsidianCard(
        padding: const EdgeInsets.all(14),
        borderRadius: 18,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppTheme.amber.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(LucideIcons.flame, size: 16, color: AppTheme.amber),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Check-In Harian • Jangan Sampai Lupa!',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Belum ada catatan transaksi hari ini.',
                        style: TextStyle(fontSize: 11, color: secondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        openQuickActionSheet(context, autoFocusSmartInput: true),
                    icon: const Icon(LucideIcons.zap, size: 14),
                    label: const Text('Catat Kilat', style: TextStyle(fontSize: 12)),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      minimumSize: Size.zero,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      HapticFeedback.lightImpact();
                      await ref.read(habitServiceProvider).markNoSpendDay(DateTime.now());
                      ref.invalidate(habitStatusProvider);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Mantap! Hari ini ditandai Tanpa Belanja 🎉'),
                            backgroundColor: AppTheme.emerald,
                          ),
                        );
                      }
                    },
                    icon: const Icon(LucideIcons.circleCheck, size: 14),
                    label: const Text('Tanpa Belanja', style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      minimumSize: Size.zero,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactInsightBanner extends ConsumerWidget {
  const _CompactInsightBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insights = ref.watch(insightsProvider).valueOrNull ?? <FinancialInsight>[];
    if (insights.isEmpty) return const SizedBox.shrink();
    final top = insights.first;

    final (Color col, IconData icon) = switch (top.type) {
      InsightType.danger => (AppTheme.rose, LucideIcons.circleAlert),
      InsightType.warning => (AppTheme.amber, LucideIcons.triangleAlert),
      InsightType.success => (AppTheme.emerald, LucideIcons.sparkles),
      InsightType.info => (AppTheme.sky, LucideIcons.chartLine),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ObsidianCard(
        onTap: () => context.go('/reports'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        borderRadius: 16,
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: col.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: col),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                top.message,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.35),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(LucideIcons.chevronRight, size: 18, color: AppTheme.secondaryText(context)),
          ],
        ),
      ),
    );
  }
}

class _PocketsCarousel extends ConsumerWidget {
  const _PocketsCarousel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(plansProvider).valueOrNull ?? <PlanAllocation>[];
    final lockedIds = ref.watch(lockedPlanIdsProvider).valueOrNull ?? <String>{};
    final metaMap = ref.watch(planVisualMetaProvider).valueOrNull ?? {};
    final visible = ref.watch(balanceVisibleProvider);

    final active = plans
        .where((p) =>
            p.status == PlanStatus.active ||
            p.status == PlanStatus.funded ||
            p.status == PlanStatus.overdue)
        .toList();

    if (active.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Kantong Rencana',
          actionLabel: 'Semua',
          onAction: () => context.go('/plans'),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 146,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: active.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, idx) {
              final plan = active[idx];
              final meta = metaMap[plan.id];
              final accent = Color(meta?.color ?? 0xFF059669);
              final iconName = meta?.icon ?? 'savings';
              final isLocked = lockedIds.contains(plan.id);
              final pct = plan.targetAmount > 0
                  ? (plan.currentAmount / plan.targetAmount).clamp(0.0, 1.0)
                  : 0.0;
              final isFunded = plan.status == PlanStatus.funded;

              return SizedBox(
                width: 224,
                child: ObsidianCard(
                  onTap: () => context.push('/plans/${plan.id}'),
                  padding: const EdgeInsets.all(14),
                  borderRadius: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Center(
                              child: CategoryIconView(
                                iconName: iconName,
                                color: accent,
                                size: 18,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              plan.name,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isLocked)
                            Icon(LucideIcons.lock,
                                size: 14, color: AppTheme.secondaryText(context)),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        visible ? formatCurrency(plan.currentAmount) : '••••••',
                        style: AppTheme.moneyStyle(context, fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            visible
                                ? 'dari ${formatCompactCurrency(plan.targetAmount)}'
                                : '••••',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppTheme.secondaryText(context),
                            ),
                          ),
                          Text(
                            isFunded ? '100% ✓' : '${(pct * 100).round()}%',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isFunded ? AppTheme.emerald : accent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 6,
                          backgroundColor: AppTheme.subtleFill(context),
                          valueColor: AlwaysStoppedAnimation(
                            isFunded ? AppTheme.emerald : accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Transaksi terakhir langsung tampil bersih tanpa perlu tombol "Buka/Tutup" (standar Monzo/Revolut).
class _RecentTransactionsSection extends ConsumerWidget {
  const _RecentTransactionsSection({
    required this.visible,
    required this.txsAsync,
  });

  final bool visible;
  final AsyncValue<List<Transaction>> txsAsync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(allCategoriesProvider).valueOrNull ?? <Category>[];
    final accounts = ref.watch(allAccountsProvider).valueOrNull ?? <Account>[];
    final catsById = {for (final c in cats) c.id: c};
    final accountsById = {for (final a in accounts) a.id: a};
    final secondary = AppTheme.secondaryText(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Aktivitas Terakhir',
          actionLabel: 'Lihat Semua',
          onAction: () => context.go('/transactions'),
        ),
        const SizedBox(height: 10),
        txsAsync.when(
          loading: () => const ObsidianCard(
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => ObsidianCard(child: Text('Error: $e')),
          data: (txs) {
            final recent = txs.take(5).toList();
            if (recent.isEmpty) {
              return ObsidianCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(LucideIcons.receiptText, size: 32, color: secondary),
                    const SizedBox(height: 8),
                    const Text(
                      'Belum ada transaksi',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tekan tombol + di tengah bawah untuk mencatat transaksi pertama Anda.',
                      style: TextStyle(fontSize: 12, color: secondary),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              );
            }

            return ObsidianCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < recent.length; i++) ...[
                    if (i > 0) const Divider(indent: 68),
                    _RecentTxTile(
                      tx: recent[i],
                      visible: visible,
                      category: catsById[recent[i].categoryId],
                      account: accountsById[recent[i].accountId],
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _RecentTxTile extends ConsumerWidget {
  const _RecentTxTile({
    required this.tx,
    required this.visible,
    this.category,
    this.account,
  });

  final Transaction tx;
  final bool visible;
  final Category? category;
  final Account? account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isIncome = tx.type == TransactionTypes.income ||
        (tx.type == TransactionTypes.adjustment && tx.amount > 0);
    final isTransfer = tx.type == TransactionTypes.transfer;
    final secondary = AppTheme.secondaryText(context);

    final color = isIncome
        ? AppTheme.emerald
        : isTransfer
            ? AppTheme.sky
            : AppTheme.rose;
    final sign = isTransfer ? '' : (isIncome ? '+' : '-');
    final title = tx.note.isNotEmpty
        ? tx.note
        : (category?.name ?? TransactionTypes.label(tx.type));

    return InkWell(
      onTap: () => showTransactionDetailModal(context, ref, tx),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: (category != null ? Color(category!.color) : color)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: category != null
                    ? CategoryIconView(
                        iconName: category!.icon,
                        color: Color(category!.color),
                        size: 20,
                      )
                    : Icon(
                        isIncome
                            ? LucideIcons.arrowDownLeft
                            : isTransfer
                                ? LucideIcons.arrowLeftRight
                                : LucideIcons.arrowUpRight,
                        size: 20,
                        color: color,
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${account?.name ?? 'Rekening'} • ${groupedDateLabel(tx.date)}',
                    style: TextStyle(fontSize: 12, color: secondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              visible ? '$sign${formatCurrency(tx.amount.abs())}' : '••••••',
              style: AppTheme.moneyStyle(
                context,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isIncome
                    ? AppTheme.emerald
                    : isTransfer
                        ? AppTheme.sky
                        : AppTheme.primaryText(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
