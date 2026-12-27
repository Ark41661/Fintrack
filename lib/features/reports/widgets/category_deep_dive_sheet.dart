import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:fintrack/features/transactions/widgets/transaction_detail_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Future<void> showCategoryDeepDiveSheet(
  BuildContext context,
  WidgetRef ref, {
  required Category category,
  int? year,
  int? month,
}) {
  final now = DateTime.now();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CategoryDeepDiveSheet(
      category: category,
      year: year ?? now.year,
      month: month ?? now.month,
    ),
  );
}

class _CategoryDeepDiveSheet extends ConsumerWidget {
  const _CategoryDeepDiveSheet({
    required this.category,
    required this.year,
    required this.month,
  });

  final Category category;
  final int year;
  final int month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allTxs = ref.watch(transactionsProvider).valueOrNull ?? <Transaction>[];
    final accounts = ref.watch(allAccountsProvider).valueOrNull ?? <Account>[];
    final overrides = ref.watch(category503020TagsProvider).valueOrNull ?? {};
    final catIntel = ref.watch(categoryIntelligenceServiceProvider);
    final accountsById = {for (final a in accounts) a.id: a};

    final prevDate = DateTime(year, month - 1, 1);
    final currentTxs = allTxs
        .where((t) =>
            t.categoryId == category.id &&
            t.date.year == year &&
            t.date.month == month)
        .toList();
    final prevTxs = allTxs
        .where((t) =>
            t.categoryId == category.id &&
            t.date.year == prevDate.year &&
            t.date.month == prevDate.month)
        .toList();

    final currentTotal = currentTxs.fold<double>(0, (s, t) => s + t.amount.abs());
    final prevTotal = prevTxs.fold<double>(0, (s, t) => s + t.amount.abs());
    final avgPerTx = currentTxs.isNotEmpty ? currentTotal / currentTxs.length : 0.0;

    final double? momDeltaPct =
        prevTotal > 0 ? ((currentTotal - prevTotal) / prevTotal * 100) : null;

    final bucket = catIntel.resolveBucket(category, overrides);
    final accent = Color(category.color);
    final secondary = AppTheme.secondaryText(context);
    final isExpense = category.type == CategoryTypes.expense;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: secondary.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: CategoryIconView(
                      iconName: category.icon,
                      color: accent,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.name,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Text(
                            'Bulan $month/$year',
                            style: TextStyle(fontSize: 12, color: secondary),
                          ),
                          if (isExpense) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: Color(bucket.colorHex).withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                bucket.shortLabel,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Color(bucket.colorHex),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(LucideIcons.x, size: 20),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _MetricTile(
                        label: 'Total Bulan Ini',
                        value: formatCompactCurrency(currentTotal),
                        color: isExpense ? AppTheme.rose : AppTheme.emerald,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _MetricTile(
                        label: 'Rata-rata / Tx',
                        value: formatCompactCurrency(avgPerTx),
                        color: AppTheme.primaryText(context),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _MetricTile(
                        label: 'vs Bln Lalu',
                        value: momDeltaPct == null
                            ? (prevTotal == 0 && currentTotal > 0 ? 'Baru' : '—')
                            : '${momDeltaPct >= 0 ? '+' : ''}${momDeltaPct.toStringAsFixed(0)}%',
                        color: momDeltaPct == null
                            ? secondary
                            : (isExpense
                                ? (momDeltaPct > 0 ? AppTheme.rose : AppTheme.emerald)
                                : (momDeltaPct >= 0 ? AppTheme.emerald : AppTheme.rose)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Daftar Transaksi (${currentTxs.length})',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                if (currentTxs.isEmpty)
                  ObsidianCard(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Text(
                        'Belum ada transaksi pada kategori ini di bulan $month/$year.',
                        style: TextStyle(fontSize: 12, color: secondary),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else
                  ObsidianCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        for (var i = 0; i < currentTxs.length; i++) ...[
                          if (i > 0) const Divider(indent: 16, endIndent: 16),
                          ListTile(
                            onTap: () {
                              Navigator.pop(context);
                              showTransactionDetailModal(context, ref, currentTxs[i]);
                            },
                            title: Text(
                              currentTxs[i].note.isNotEmpty
                                  ? currentTxs[i].note
                                  : category.name,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${accountsById[currentTxs[i].accountId]?.name ?? 'Dompet'} • ${groupedDateLabel(currentTxs[i].date)}',
                              style: TextStyle(fontSize: 11, color: secondary),
                            ),
                            trailing: Text(
                              '${isExpense ? '-' : '+'}${formatCurrency(currentTxs[i].amount.abs())}',
                              style: AppTheme.moneyStyle(
                                context,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: isExpense ? AppTheme.rose : AppTheme.emerald,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.subtleFill(context),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10, color: AppTheme.secondaryText(context)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTheme.moneyStyle(
              context,
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
