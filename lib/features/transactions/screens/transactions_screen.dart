import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/delete_verification_modal.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:fintrack/features/accounts/widgets/account_modal.dart';
import 'package:fintrack/features/accounts/widgets/quick_reconcile_modal.dart';
import 'package:fintrack/features/transactions/widgets/transaction_detail_modal.dart';
import 'package:fintrack/features/transactions/widgets/transfer_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Halaman Dompet & Riwayat bergaya Apple Wallet + Monzo Grouped Feed + Swipe Actions.
class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});
  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  String _query = '';
  String _typeFilter = 'all';

  @override
  Widget build(BuildContext context) {
    final visible = ref.watch(balanceVisibleProvider);
    final accountsAsync = ref.watch(allAccountsProvider);
    final transactionsAsync = ref.watch(transactionsProvider);
    final balancesMap = ref.watch(accountBalancesProvider).valueOrNull ?? {};
    final lockedMap = ref.watch(accountLockedAmountsProvider).valueOrNull ?? {};
    final categories = ref.watch(allCategoriesProvider).valueOrNull ?? <Category>[];
    final accounts = accountsAsync.valueOrNull ?? <Account>[];
    final activeAccounts = accounts.where((a) => a.isActive).toList();
    final categoriesById = {for (final c in categories) c.id: c};
    final accountsById = {for (final a in accounts) a.id: a};
    final secondary = AppTheme.secondaryText(context);

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        title: const Text('Dompet'),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.handCoins, size: 20),
            tooltip: 'Hutang & Piutang',
            onPressed: () => context.push('/debts'),
          ),
          TextButton.icon(
            onPressed: () {
              HapticFeedback.selectionClick();
              showTransferModal(context, ref);
            },
            icon: const Icon(LucideIcons.arrowLeftRight, size: 17),
            label: const Text('Transfer', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          IconButton(
            icon: const Icon(LucideIcons.plus, size: 21),
            tooltip: 'Tambah dompet',
            onPressed: () => showAccountModal(context, ref),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          HapticFeedback.lightImpact();
          invalidateFinancialData(ref);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(0, 4, 0, 110),
          children: [
            // Apple Wallet / Bank Jago style visual card carousel
            SizedBox(
              height: 174,
              child: activeAccounts.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: ObsidianCard(
                        onTap: () => showAccountModal(context, ref),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(LucideIcons.wallet,
                                size: 32, color: secondary),
                            const SizedBox(height: 8),
                            const Text(
                              'Tambahkan Dompet Pertama Anda',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Bank, E-Wallet, Tunai, atau Investasi',
                              style: TextStyle(fontSize: 12, color: secondary),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: activeAccounts.length + 1,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, idx) {
                        if (idx == activeAccounts.length) {
                          return _AddWalletCard(
                            onTap: () => showAccountModal(context, ref),
                          );
                        }
                        final acc = activeAccounts[idx];
                        final bal = balancesMap[acc.id] ?? acc.initialBalance;
                        return _VisualWalletCard(
                          account: acc,
                          balance: bal,
                          locked: lockedMap[acc.id] ?? 0,
                          visible: visible,
                          onTap: () => context.push('/accounts/${acc.id}'),
                          onTransfer: () =>
                              showTransferModal(context, ref, defaultFromId: acc.id),
                          onReconcile: () => showQuickReconcileModal(
                            context,
                            ref,
                            account: acc,
                            currentRecordedBalance: bal,
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 20),
            // Search & Filters
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeader(title: 'Riwayat Mutasi'),
                  const SizedBox(height: 10),
                  TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: const InputDecoration(
                      hintText: 'Cari catatan, kategori, atau nama dompet...',
                      prefixIcon: Icon(LucideIcons.search, size: 19),
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final f in const [
                          ('all', 'Semua'),
                          (TransactionTypes.expense, 'Pengeluaran'),
                          (TransactionTypes.income, 'Pemasukan'),
                          (TransactionTypes.transfer, 'Transfer'),
                          (TransactionTypes.adjustment, 'Koreksi'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(f.$2),
                              selected: _typeFilter == f.$1,
                              onSelected: (_) {
                                HapticFeedback.selectionClick();
                                setState(() => _typeFilter = f.$1);
                              },
                              selectedColor: AppTheme.accentPrimary(context),
                              labelStyle: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _typeFilter == f.$1
                                    ? AppTheme.accentOnPrimary(context)
                                    : secondary,
                              ),
                              side: BorderSide.none,
                              backgroundColor: AppTheme.surfaceCard(context),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tip: Geser kanan untuk edit, geser kiri untuk hapus',
                    style: TextStyle(fontSize: 11, color: secondary),
                  ),
                  const SizedBox(height: 12),
                  transactionsAsync.when(
                    loading: () => const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(),
                      ),
                    ),
                    error: (e, _) => Center(child: Text('Error: $e')),
                    data: (transactions) {
                      final q = _query.trim().toLowerCase();
                      final filtered = transactions.where((tx) {
                        if (_typeFilter != 'all' && tx.type != _typeFilter) return false;
                        if (q.isEmpty) return true;
                        final noteMatch = tx.note.toLowerCase().contains(q);
                        final accName = accountsById[tx.accountId]?.name.toLowerCase() ?? '';
                        final catName = categoriesById[tx.categoryId]?.name.toLowerCase() ?? '';
                        return noteMatch || accName.contains(q) || catName.contains(q);
                      }).toList();

                      if (filtered.isEmpty) {
                        return ObsidianCard(
                          padding: const EdgeInsets.all(28),
                          child: Center(
                            child: Text(
                              'Belum ada transaksi yang cocok',
                              style: TextStyle(fontSize: 13, color: secondary),
                            ),
                          ),
                        );
                      }

                      // Group by date key (yyyy-mm-dd)
                      final grouped = <String, List<Transaction>>{};
                      for (final tx in filtered) {
                        final key = '${tx.date.year}-${tx.date.month}-${tx.date.day}';
                        grouped.putIfAbsent(key, () => []).add(tx);
                      }

                      return Column(
                        children: grouped.entries.map((entry) {
                          final dayTxs = entry.value;
                          final dayDate = dayTxs.first.date;
                          double dayNet = 0;
                          for (final t in dayTxs) {
                            if (t.type == TransactionTypes.income) {
                              dayNet += t.amount;
                            } else if (t.type == TransactionTypes.expense) {
                              dayNet -= t.amount;
                            } else if (t.type == TransactionTypes.transfer) {
                              dayNet -= t.feeAmount;
                            } else if (t.type == TransactionTypes.adjustment) {
                              dayNet += t.amount;
                            }
                          }

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        groupedDateLabel(dayDate),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: secondary,
                                        ),
                                      ),
                                      if (dayNet != 0)
                                        Text(
                                          visible
                                              ? '${dayNet > 0 ? '+' : '-'}${formatCurrency(dayNet.abs())}'
                                              : '••••',
                                          style: AppTheme.moneyStyle(
                                            context,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: dayNet > 0 ? AppTheme.emerald : secondary,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                ObsidianCard(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Column(
                                    children: [
                                      for (var i = 0; i < dayTxs.length; i++) ...[
                                        if (i > 0) const Divider(indent: 68),
                                        _SwipeableTxRow(
                                          tx: dayTxs[i],
                                          visible: visible,
                                          category: categoriesById[dayTxs[i].categoryId],
                                          account: accountsById[dayTxs[i].accountId],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VisualWalletCard extends StatelessWidget {
  const _VisualWalletCard({
    required this.account,
    required this.balance,
    required this.locked,
    required this.visible,
    required this.onTap,
    required this.onTransfer,
    required this.onReconcile,
  });

  final Account account;
  final double balance;
  final double locked;
  final bool visible;
  final VoidCallback onTap;
  final VoidCallback onTransfer;
  final VoidCallback onReconcile;

  @override
  Widget build(BuildContext context) {
    final baseColor = Color(account.color);
    final hsl = HSLColor.fromColor(baseColor);
    final deeper = hsl.withLightness((hsl.lightness * 0.52).clamp(0.10, 0.35)).toColor();
    final mid = hsl.withLightness((hsl.lightness * 0.68).clamp(0.16, 0.45)).toColor();
    final free = (balance - locked).clamp(0.0, double.infinity).toDouble();

    final IconData iconData = switch (account.type) {
      AccountTypes.bank => LucideIcons.landmark,
      AccountTypes.ewallet => LucideIcons.smartphone,
      AccountTypes.cash => LucideIcons.banknote,
      AccountTypes.investment => LucideIcons.trendingUp,
      _ => LucideIcons.wallet,
    };

    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(24),
      child: Container(
        width: 280,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [mid, deeper],
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: deeper.withValues(alpha: 0.28),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(iconData, size: 18, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${AccountTypes.label(account.type)}${account.accountNumber != null && account.accountNumber!.isNotEmpty ? ' • ${account.accountNumber}' : ''}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Tooltip(
                  message: 'Cek Saldo Aktual',
                  child: InkWell(
                    onTap: onReconcile,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(LucideIcons.calculator, size: 15, color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Tooltip(
                  message: 'Transfer',
                  child: InkWell(
                    onTap: onTransfer,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(LucideIcons.arrowLeftRight, size: 15, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              visible ? formatCurrency(balance) : '••••••••',
              style: const TextStyle(
                fontFamily: AppTheme.fontFamily,
                fontFeatures: [FontFeature.tabularFigures()],
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Bebas: ${visible ? formatCompactCurrency(free) : '••••'}',
                    style: const TextStyle(
                      color: Color(0xFFA7F3D0),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (locked > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Terkunci: ${visible ? formatCompactCurrency(locked) : '••••'}',
                      style: const TextStyle(
                        color: AppTheme.amberBright,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AddWalletCard extends StatelessWidget {
  const _AddWalletCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.secondaryText(context);
    return SizedBox(
      width: 112,
      child: ObsidianCard(
        onTap: onTap,
        borderRadius: 24,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppTheme.subtleFill(context),
                shape: BoxShape.circle,
              ),
              child: Icon(LucideIcons.plus, size: 20, color: AppTheme.primaryText(context)),
            ),
            const SizedBox(height: 8),
            Text(
              'Tambah\nDompet',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: secondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwipeableTxRow extends ConsumerWidget {
  const _SwipeableTxRow({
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
    final isAdjustment = tx.type == TransactionTypes.adjustment;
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

    return Dismissible(
      key: ValueKey('swipe_tx_${tx.id}'),
      direction: isAdjustment ? DismissDirection.endToStart : DismissDirection.horizontal,
      confirmDismiss: (direction) async {
        HapticFeedback.lightImpact();
        if (direction == DismissDirection.startToEnd) {
          context.push('/transaction/${tx.id}/edit');
          return false;
        }
        await showDeleteVerificationModal(context, ref, tx);
        return false;
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        color: AppTheme.emerald.withValues(alpha: 0.16),
        child: const Row(
          children: [
            Icon(LucideIcons.pencil, color: AppTheme.emerald, size: 17),
            SizedBox(width: 6),
            Text('Edit',
                style: TextStyle(
                    color: AppTheme.emerald, fontWeight: FontWeight.w700, fontSize: 12)),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: AppTheme.rose.withValues(alpha: 0.16),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text('Hapus',
                style: TextStyle(
                    color: AppTheme.rose, fontWeight: FontWeight.w700, fontSize: 12)),
            SizedBox(width: 6),
            Icon(LucideIcons.trash2, color: AppTheme.rose, size: 17),
          ],
        ),
      ),
      child: InkWell(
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
                      '${account?.name ?? 'Rekening'}${category != null ? ' • ${category!.name}' : ''}',
                      style: TextStyle(fontSize: 12, color: secondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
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
                  if (isTransfer && tx.feeAmount > 0)
                    Text(
                      'Admin ${formatCurrency(tx.feeAmount)}',
                      style: TextStyle(fontSize: 10, color: secondary),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
