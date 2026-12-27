import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/smart_input_parser.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:fintrack/features/plans/widgets/plan_modal.dart';
import 'package:fintrack/features/transactions/widgets/salary_sorter_modal.dart';
import 'package:fintrack/features/transactions/widgets/transaction_modal.dart';
import 'package:fintrack/features/transactions/widgets/transfer_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Helper global agar Catat Kilat bisa dibuka dari tombol +, Daily Check-In,
/// Draft Inbox, maupun Android App Shortcut / Quick Settings Tile.
Future<void> openQuickActionSheet(
  BuildContext context, {
  String? initialSmartText,
  bool autoFocusSmartInput = false,
}) {
  HapticFeedback.mediumImpact();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _QuickActionBottomSheet(
      parentContext: context,
      initialSmartText: initialSmartText,
      autoFocusSmartInput: autoFocusSmartInput,
    ),
  );
}

/// 4-Tab Clean Bottom Navigation + Center Quick-Action (+) FAB (Revolut / Wise / Monzo style).
class MainShell extends ConsumerWidget {
  const MainShell({super.key, required this.child});

  final Widget child;

  int _currentIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    if (location.startsWith('/transactions') || location.startsWith('/accounts')) return 1;
    if (location.startsWith('/plans') ||
        location.startsWith('/budgets') ||
        location.startsWith('/recurring')) {
      return 2;
    }
    if (location.startsWith('/reports')) return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = _currentIndex(context);
    final isDark = AppTheme.isDark(context);

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      body: child,
      bottomNavigationBar: Container(
        padding: EdgeInsets.only(
          left: 8,
          right: 8,
          top: 8,
          bottom: MediaQuery.of(context).padding.bottom + 8,
        ),
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard(context),
          border: Border(top: BorderSide(color: AppTheme.hairline(context))),
        ),
        child: Row(
          children: [
            _NavItem(
              index: 0,
              activeIndex: index,
              label: 'Beranda',
              icon: LucideIcons.house,
              activeIcon: LucideIcons.house,
              onTap: () => context.go('/'),
            ),
            _NavItem(
              index: 1,
              activeIndex: index,
              label: 'Dompet',
              icon: LucideIcons.wallet,
              activeIcon: LucideIcons.wallet,
              onTap: () => context.go('/transactions'),
            ),
            // Center Quick Action Button (+)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Semantics(
                button: true,
                label: 'Catat transaksi cepat',
                child: InkWell(
                  onTap: () => openQuickActionSheet(context),
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    width: 52,
                    height: 46,
                    decoration: BoxDecoration(
                      color: isDark ? AppTheme.emeraldBright : AppTheme.obsidian,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: (isDark ? AppTheme.emerald : AppTheme.obsidian)
                              .withValues(alpha: 0.25),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(
                      LucideIcons.plus,
                      size: 24,
                      color: isDark ? const Color(0xFF052E16) : Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            _NavItem(
              index: 2,
              activeIndex: index,
              label: 'Rencana',
              icon: LucideIcons.piggyBank,
              activeIcon: LucideIcons.piggyBank,
              onTap: () => context.go('/plans'),
            ),
            _NavItem(
              index: 3,
              activeIndex: index,
              label: 'Analitik',
              icon: LucideIcons.chartLine,
              activeIcon: LucideIcons.chartLine,
              onTap: () => context.go('/reports'),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionBottomSheet extends ConsumerStatefulWidget {
  const _QuickActionBottomSheet({
    required this.parentContext,
    this.initialSmartText,
    this.autoFocusSmartInput = false,
  });

  final BuildContext parentContext;
  final String? initialSmartText;
  final bool autoFocusSmartInput;

  @override
  ConsumerState<_QuickActionBottomSheet> createState() =>
      _QuickActionBottomSheetState();
}

class _QuickActionBottomSheetState
    extends ConsumerState<_QuickActionBottomSheet> {
  late final TextEditingController _smartCtrl;
  bool _savingSmart = false;
  String? _overrideCategoryId;
  String? _overrideAccountId;
  String? _lastParsedType;

  @override
  void initState() {
    super.initState();
    _smartCtrl = TextEditingController(text: widget.initialSmartText ?? '');
  }

  @override
  void dispose() {
    _smartCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCategoryOverride({
    required List<Category> categories,
    required String txType,
    required String? currentCatId,
  }) async {
    final eligible = categories
        .where((c) => !c.isArchived && c.type == txType)
        .toList();
    if (eligible.isEmpty) return;

    final chosen = await showModalBottomSheet<Category>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard(ctx),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(ctx).padding.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pilih Kategori (Otomatis Dipelajari)',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'FinTrack akan mengingat pilihan ini agar otomatis benar lain kali.',
              style: TextStyle(fontSize: 11, color: AppTheme.secondaryText(ctx)),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.45,
                children: eligible.map((cat) {
                  final sel = cat.id == currentCatId;
                  final col = Color(cat.color);
                  return InkWell(
                    onTap: () => Navigator.pop(ctx, cat),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: sel
                            ? col.withValues(alpha: 0.20)
                            : AppTheme.subtleFill(ctx),
                        borderRadius: BorderRadius.circular(14),
                        border: sel ? Border.all(color: col, width: 1.5) : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CategoryIconView(
                            iconName: cat.icon,
                            color: col,
                            size: 19,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            cat.name,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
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
            ),
          ],
        ),
      ),
    );

    if (chosen != null && mounted) {
      HapticFeedback.selectionClick();
      setState(() => _overrideCategoryId = chosen.id);
    }
  }

  Future<void> _pickAccountOverride({
    required List<Account> accounts,
    required String? currentAccId,
  }) async {
    if (accounts.isEmpty) return;
    final chosen = await showModalBottomSheet<Account>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard(ctx),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(ctx).padding.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pilih Dompet',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            ...accounts.map((acc) {
              final sel = acc.id == currentAccId;
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                leading: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Color(acc.color).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(LucideIcons.wallet, size: 17, color: Color(acc.color)),
                ),
                title: Text(acc.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                trailing: sel ? const Icon(LucideIcons.check, size: 18, color: AppTheme.emerald) : null,
                onTap: () => Navigator.pop(ctx, acc),
              );
            }),
          ],
        ),
      ),
    );
    if (chosen != null && mounted) {
      HapticFeedback.selectionClick();
      setState(() => _overrideAccountId = chosen.id);
    }
  }

  Future<void> _saveSmart({
    required ParsedQuickTransaction parsed,
    required Account? account,
    required Category? category,
    required bool learnedFromOverride,
  }) async {
    if (_savingSmart) return;
    if (account == null) {
      ScaffoldMessenger.of(widget.parentContext).showSnackBar(
        const SnackBar(content: Text('Buat dompet terlebih dahulu di tab Dompet')),
      );
      return;
    }
    if (category == null) {
      ScaffoldMessenger.of(widget.parentContext).showSnackBar(
        const SnackBar(content: Text('Kategori aktif tidak ditemukan')),
      );
      return;
    }

    final messenger = ScaffoldMessenger.of(widget.parentContext);
    setState(() => _savingSmart = true);
    try {
      final svc = ref.read(transactionServiceProvider);
      if (parsed.type == TransactionTypes.income) {
        await svc.addIncome(
          accountId: account.id,
          amount: parsed.amount,
          categoryId: category.id,
          date: DateTime.now(),
          note: parsed.note,
        );
      } else {
        await svc.addExpense(
          accountId: account.id,
          amount: parsed.amount,
          categoryId: category.id,
          date: DateTime.now(),
          note: parsed.note,
        );
      }

      // Auto-learn offline so next time this keyword maps directly to the chosen category!
      if (learnedFromOverride || parsed.note.trim().isNotEmpty) {
        await ref.read(categoryIntelligenceServiceProvider).learnFromNote(
              note: parsed.note,
              categoryId: category.id,
            );
      }

      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (mounted) {
        Navigator.pop(context);
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            learnedFromOverride
                ? 'Tercatat & dipelajari: ${parsed.note} → ${category.name} (${formatRupiah(parsed.amount)})'
                : 'Tercatat: ${parsed.note} ${formatRupiah(parsed.amount)} (${account.name})',
          ),
          backgroundColor: AppTheme.emerald,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Gagal: ${e.toString().replaceFirst('Exception: ', '')}'),
          backgroundColor: AppTheme.rose,
        ),
      );
    } finally {
      if (mounted) setState(() => _savingSmart = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).valueOrNull ?? <Account>[];
    final categories = ref.watch(allCategoriesProvider).valueOrNull ?? <Category>[];
    final customRules = ref.watch(categoryKeywordRulesProvider).valueOrNull ?? {};
    final recentTxs = ref.watch(recentTransactionsProvider).valueOrNull ?? <Transaction>[];
    final parser = ref.watch(smartInputParserProvider);

    final parsed = parser.parse(
      _smartCtrl.text,
      accounts: accounts,
      categories: categories,
      customKeywordRules: customRules,
      recentHistory: recentTxs,
    );

    if (parsed != null && _lastParsedType != parsed.type) {
      _lastParsedType = parsed.type;
      _overrideCategoryId = null;
    }

    final resolvedCategory = parsed == null
        ? null
        : (_overrideCategoryId != null
            ? categories.where((c) => c.id == _overrideCategoryId).firstOrNull ?? parsed.category
            : parsed.category);

    final resolvedAccount = parsed == null
        ? null
        : (_overrideAccountId != null
            ? accounts.where((a) => a.id == _overrideAccountId).firstOrNull ?? parsed.account
            : parsed.account);

    final secondary = AppTheme.secondaryText(context);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: secondary.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Row(
              children: [
                Icon(LucideIcons.sparkles, size: 16, color: AppTheme.emerald),
                SizedBox(width: 6),
                Text(
                  'Catat Kilat (Offline • Auto-Learn)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _smartCtrl,
              autofocus: widget.autoFocusSmartInput,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) {
                if (parsed != null) {
                  _saveSmart(
                    parsed: parsed,
                    account: resolvedAccount,
                    category: resolvedCategory,
                    learnedFromOverride: _overrideCategoryId != null,
                  );
                }
              },
              decoration: InputDecoration(
                hintText: 'Contoh: "Kebab 25rb gopay" atau "Gaji +8jt bca"',
                hintStyle: const TextStyle(fontSize: 12),
                prefixIcon: const Icon(LucideIcons.zap, size: 17),
                suffixIcon: parsed != null
                    ? IconButton(
                        onPressed: _savingSmart
                            ? null
                            : () => _saveSmart(
                                  parsed: parsed,
                                  account: resolvedAccount,
                                  category: resolvedCategory,
                                  learnedFromOverride: _overrideCategoryId != null,
                                ),
                        icon: _savingSmart
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(LucideIcons.check,
                                size: 18, color: AppTheme.emerald),
                        tooltip: 'Simpan langsung',
                      )
                    : null,
              ),
            ),
            if (parsed != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (parsed.type == TransactionTypes.income
                          ? AppTheme.emerald
                          : AppTheme.rose)
                      .withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: (parsed.type == TransactionTypes.income
                            ? AppTheme.emerald
                            : AppTheme.rose)
                        .withValues(alpha: 0.30),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          parsed.type == TransactionTypes.income
                              ? LucideIcons.arrowDownLeft
                              : LucideIcons.arrowUpRight,
                          size: 16,
                          color: parsed.type == TransactionTypes.income
                              ? AppTheme.emerald
                              : AppTheme.rose,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${parsed.note} • ${formatRupiah(parsed.amount)}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: _savingSmart
                              ? null
                              : () => _saveSmart(
                                    parsed: parsed,
                                    account: resolvedAccount,
                                    category: resolvedCategory,
                                    learnedFromOverride: _overrideCategoryId != null,
                                  ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.emerald,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            minimumSize: Size.zero,
                          ),
                          child: const Text(
                            'Simpan',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        // Tappable Category Pill (with Auto-Learn!)
                        InkWell(
                          onTap: () => _pickCategoryOverride(
                            categories: categories,
                            txType: parsed.type,
                            currentCatId: resolvedCategory?.id,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceCard(context),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppTheme.hairline(context)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (resolvedCategory != null)
                                  CategoryIconView(
                                    iconName: resolvedCategory.icon,
                                    color: Color(resolvedCategory.color),
                                    size: 13,
                                  )
                                else
                                  Icon(LucideIcons.tag, size: 12, color: secondary),
                                const SizedBox(width: 5),
                                Text(
                                  resolvedCategory?.name ?? 'Pilih Kategori',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 3),
                                Icon(LucideIcons.chevronDown, size: 12, color: secondary),
                              ],
                            ),
                          ),
                        ),
                        // Tappable Wallet Pill
                        InkWell(
                          onTap: () => _pickAccountOverride(
                            accounts: accounts,
                            currentAccId: resolvedAccount?.id,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceCard(context),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppTheme.hairline(context)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.wallet,
                                  size: 12,
                                  color: resolvedAccount != null
                                      ? Color(resolvedAccount.color)
                                      : secondary,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  resolvedAccount?.name ?? 'Pilih Dompet',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 3),
                                Icon(LucideIcons.chevronDown, size: 12, color: secondary),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'Aksi Cepat',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _QuickSheetTile(
                    icon: LucideIcons.arrowUpRight,
                    label: 'Pengeluaran',
                    color: AppTheme.rose,
                    onTap: () {
                      Navigator.pop(context);
                      showTransactionModal(
                        widget.parentContext,
                        ref,
                        initialType: TransactionTypes.expense,
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickSheetTile(
                    icon: LucideIcons.arrowDownLeft,
                    label: 'Pemasukan',
                    color: AppTheme.emerald,
                    onTap: () {
                      Navigator.pop(context);
                      showTransactionModal(
                        widget.parentContext,
                        ref,
                        initialType: TransactionTypes.income,
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickSheetTile(
                    icon: LucideIcons.arrowLeftRight,
                    label: 'Transfer',
                    color: AppTheme.sky,
                    onTap: () {
                      Navigator.pop(context);
                      showTransferModal(widget.parentContext, ref);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _QuickSheetTile(
                    icon: LucideIcons.split,
                    label: 'Bagi Gaji',
                    color: AppTheme.emerald,
                    onTap: () {
                      Navigator.pop(context);
                      showSalarySorterModal(widget.parentContext, ref);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickSheetTile(
                    icon: LucideIcons.piggyBank,
                    label: 'Kantong Baru',
                    color: AppTheme.amber,
                    onTap: () {
                      Navigator.pop(context);
                      showPlanModal(
                        widget.parentContext,
                        ref,
                        mode: PlanModalMode.create,
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickSheetTile(
                    icon: LucideIcons.users,
                    label: 'Patungan',
                    color: const Color(0xFF8B5CF6),
                    onTap: () {
                      Navigator.pop(context);
                      widget.parentContext.push('/split-bill');
                    },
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

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.index,
    required this.activeIndex,
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.onTap,
  });

  final int index;
  final int activeIndex;
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isActive = index == activeIndex;
    final activeColor = AppTheme.isDark(context)
        ? AppTheme.emeraldBright
        : AppTheme.obsidian;
    final inactiveColor = AppTheme.secondaryText(context);

    return Expanded(
      child: Semantics(
        button: true,
        selected: isActive,
        label: label,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 48,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isActive ? activeIcon : icon,
                  size: 21,
                  color: isActive ? activeColor : inactiveColor,
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    color: isActive ? activeColor : inactiveColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickSheetTile extends StatelessWidget {
  const _QuickSheetTile({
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
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: AppTheme.subtleFill(context),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, size: 19, color: color),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
