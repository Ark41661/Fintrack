import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/delete_verification_modal.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Future<void> showTransactionDetailModal(BuildContext context, WidgetRef ref, Transaction tx) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _DetailSheet(tx: tx),
  );
}

class _DetailSheet extends ConsumerWidget {
  const _DetailSheet({required this.tx});
  final Transaction tx;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isIncome = tx.type == TransactionTypes.income ||
        (tx.type == TransactionTypes.adjustment && tx.amount > 0);
    final isTransfer = tx.type == TransactionTypes.transfer;
    final isAdjustment = tx.type == TransactionTypes.adjustment;
    final accounts = ref.watch(allAccountsProvider).valueOrNull ?? <Account>[];
    final categories = ref.watch(allCategoriesProvider).valueOrNull ?? <Category>[];
    final plans = ref.watch(plansProvider).valueOrNull ?? <PlanAllocation>[];

    final fromAcc = accounts.where((a) => a.id == tx.accountId).firstOrNull;
    final toAcc = tx.toAccountId != null
        ? accounts.where((a) => a.id == tx.toAccountId).firstOrNull
        : null;
    final category = tx.categoryId != null
        ? categories.where((c) => c.id == tx.categoryId).firstOrNull
        : null;
    final plan = tx.planId != null
        ? plans.where((p) => p.id == tx.planId).firstOrNull
        : null;

    final surface = AppTheme.surfaceCard(context);
    final subtle = AppTheme.subtleFill(context);
    final secondary = AppTheme.secondaryText(context);
    final accentColor = isIncome
        ? AppTheme.emerald
        : isTransfer
            ? AppTheme.sky
            : AppTheme.rose;
    final sign = isTransfer ? '' : (isIncome ? '+' : '-');

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).padding.bottom + 20,
      ),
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
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: (category != null ? Color(category.color) : accentColor)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Center(
                  child: category != null
                      ? CategoryIconView(
                          iconName: category.icon,
                          color: Color(category.color),
                          size: 22,
                        )
                      : Icon(
                          isIncome
                              ? LucideIcons.arrowDownLeft
                              : isTransfer
                                  ? LucideIcons.arrowLeftRight
                                  : LucideIcons.arrowUpRight,
                          size: 21,
                          color: accentColor,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tx.note.isEmpty
                          ? (category?.name ?? TransactionTypes.label(tx.type))
                          : tx.note,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      date_util.formatDate(tx.date, showTime: true),
                      style: TextStyle(fontSize: 11, color: secondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$sign${formatCurrency(tx.amount.abs())}',
                style: AppTheme.moneyStyle(
                  context,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: accentColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: subtle,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                _rowInfo(context, label: 'Tipe', value: TransactionTypes.label(tx.type)),
                _rowInfo(
                  context,
                  label: isTransfer ? 'Dari Dompet' : 'Dompet',
                  value: fromAcc?.name ?? tx.accountId,
                ),
                if (isTransfer && tx.toAccountId != null)
                  _rowInfo(context, label: 'Ke Dompet', value: toAcc?.name ?? tx.toAccountId!),
                if (tx.categoryId != null)
                  _rowInfo(context, label: 'Kategori', value: category?.name ?? '-'),
                if (plan != null) _rowInfo(context, label: 'Kantong Rencana', value: plan.name),
                if (tx.feeAmount > 0)
                  _rowInfo(context, label: 'Biaya Admin', value: formatCurrency(tx.feeAmount)),
                _rowInfo(
                  context,
                  label: 'Catatan',
                  value: tx.note.isEmpty ? '-' : tx.note,
                  isLast: true,
                ),
              ],
            ),
          ),
          if (plan != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.emerald.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.calendar, size: 15, color: AppTheme.emerald),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Target Kantong: ${date_util.formatDate(plan.deadline)}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      context.push('/plans/${plan.id}/edit');
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                    ),
                    child: const Text('Ubah', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              if (!isAdjustment) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      Navigator.pop(context);
                      context.push('/transaction/${tx.id}/edit');
                    },
                    icon: const Icon(LucideIcons.pencil, size: 15),
                    label: const Text('Edit'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Navigator.pop(context);
                    showDeleteVerificationModal(context, ref, tx);
                  },
                  icon: const Icon(LucideIcons.trash2, size: 15),
                  label: const Text('Hapus'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.rose,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _rowInfo(
    BuildContext context, {
    required String label,
    required String value,
    bool isLast = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, color: AppTheme.secondaryText(context)),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}
