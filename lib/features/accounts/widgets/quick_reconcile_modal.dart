import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Quick Reconcile ("Cek Saldo Aktual") — solusi anti-lupa retroaktif:
/// User cukup ketik saldo asli di m-banking sekarang, FinTrack hitung selisihnya
/// dan menawarkan 1-tap catat selisih sebagai pengeluaran/pemasukan atau koreksi saldo.
Future<void> showQuickReconcileModal(
  BuildContext context,
  WidgetRef ref, {
  required Account account,
  required double currentRecordedBalance,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _QuickReconcileSheet(
      account: account,
      currentRecordedBalance: currentRecordedBalance,
    ),
  );
}

class _QuickReconcileSheet extends ConsumerStatefulWidget {
  const _QuickReconcileSheet({
    required this.account,
    required this.currentRecordedBalance,
  });

  final Account account;
  final double currentRecordedBalance;

  @override
  ConsumerState<_QuickReconcileSheet> createState() => _QuickReconcileSheetState();
}

class _QuickReconcileSheetState extends ConsumerState<_QuickReconcileSheet> {
  final _actualCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _recordAsRegularTx = true;
  String? _selectedCategoryId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _actualCtrl.text = formatRupiahNoSymbol(widget.currentRecordedBalance.clamp(0, double.infinity));
  }

  @override
  void dispose() {
    _actualCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actual = evaluateAmountExpression(_actualCtrl.text);
    final diff = actual - widget.currentRecordedBalance;
    final isShort = diff < -0.5;
    final isExtra = diff > 0.5;
    final absDiff = diff.abs();

    final expCats = ref.watch(expenseCategoriesProvider).valueOrNull ?? <Category>[];
    final incCats = ref.watch(incomeCategoriesProvider).valueOrNull ?? <Category>[];
    final relevantCats = isShort ? expCats : incCats;

    if (relevantCats.isNotEmpty &&
        (_selectedCategoryId == null ||
            !relevantCats.any((c) => c.id == _selectedCategoryId))) {
      _selectedCategoryId = relevantCats
              .where((c) => c.name.toLowerCase().contains('lain'))
              .firstOrNull
              ?.id ??
          relevantCats.first.id;
    }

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
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Color(widget.account.color).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    LucideIcons.calculator,
                    size: 18,
                    color: Color(widget.account.color),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cek Saldo • ${widget.account.name}',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Tercatat di FinTrack: ${formatCurrency(widget.currentRecordedBalance)}',
                        style: TextStyle(fontSize: 11, color: secondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(LucideIcons.x, size: 19),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'Masukkan Saldo Asli di m-Banking / Dompet Sekarang',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            BigAmountField(
              controller: _actualCtrl,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            if (!isShort && !isExtra)
              ObsidianCard(
                color: AppTheme.emerald.withValues(alpha: 0.12),
                padding: const EdgeInsets.all(12),
                child: const Row(
                  children: [
                    Icon(LucideIcons.circleCheck, size: 18, color: AppTheme.emerald),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Saldo cocok 100%! Tidak ada transaksi yang terlewat.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.emerald,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              ObsidianCard(
                color: (isShort ? AppTheme.rose : AppTheme.emerald)
                    .withValues(alpha: 0.12),
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      isShort ? LucideIcons.arrowUpRight : LucideIcons.arrowDownLeft,
                      size: 18,
                      color: isShort ? AppTheme.rose : AppTheme.emerald,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isShort
                            ? 'Ada selisih keluar ${formatCurrency(absDiff)} yang belum tercatat.'
                            : 'Ada selisih masuk ${formatCurrency(absDiff)} yang belum tercatat.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isShort ? AppTheme.rose : AppTheme.emerald,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              PillSegmentedBar<bool>(
                items: [
                  (
                    value: true,
                    label: isShort ? 'Catat Pengeluaran' : 'Catat Pemasukan',
                  ),
                  const (value: false, label: 'Koreksi Saldo'),
                ],
                selected: _recordAsRegularTx,
                onSelect: (v) => setState(() => _recordAsRegularTx = v),
              ),
              if (_recordAsRegularTx && relevantCats.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('reconcile_cat_$_selectedCategoryId'),
                  initialValue: _selectedCategoryId,
                  decoration: const InputDecoration(labelText: 'Pilih Kategori'),
                  items: relevantCats
                      .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedCategoryId = v),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
                decoration: InputDecoration(
                  labelText: 'Catatan (Opsional)',
                  hintText: isShort
                      ? 'Contoh: Jajan lupa catat minggu ini'
                      : 'Contoh: Transfer masuk / bunga',
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving
                      ? null
                      : () async {
                          setState(() => _saving = true);
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            final txSvc = ref.read(transactionServiceProvider);
                            final customNote = _noteCtrl.text.trim();
                            if (_recordAsRegularTx && _selectedCategoryId != null) {
                              if (isShort) {
                                await txSvc.addExpense(
                                  accountId: widget.account.id,
                                  amount: absDiff,
                                  categoryId: _selectedCategoryId!,
                                  date: DateTime.now(),
                                  note: customNote.isNotEmpty
                                      ? customNote
                                      : 'Selisih cek saldo (${widget.account.name})',
                                );
                              } else {
                                await txSvc.addIncome(
                                  accountId: widget.account.id,
                                  amount: absDiff,
                                  categoryId: _selectedCategoryId!,
                                  date: DateTime.now(),
                                  note: customNote.isNotEmpty
                                      ? customNote
                                      : 'Selisih cek saldo (${widget.account.name})',
                                );
                              }
                            } else {
                              await txSvc.adjustBalance(
                                accountId: widget.account.id,
                                physicalBalance: actual,
                                date: DateTime.now(),
                                note: customNote.isNotEmpty
                                    ? customNote
                                    : 'Penyesuaian saldo aktual',
                              );
                            }
                            HapticFeedback.mediumImpact();
                            invalidateFinancialData(ref);
                            if (context.mounted) Navigator.pop(context);
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Saldo ${widget.account.name} disinkronkan (${formatCurrency(actual)})',
                                ),
                                backgroundColor: AppTheme.emerald,
                              ),
                            );
                          } catch (e) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Gagal: ${e.toString().replaceFirst('Exception: ', '')}',
                                ),
                                backgroundColor: AppTheme.rose,
                              ),
                            );
                          } finally {
                            if (mounted) setState(() => _saving = false);
                          }
                        },
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(LucideIcons.check, size: 17),
                  label: Text(
                    'Sinkronkan Selisih (${formatCompactCurrency(absDiff)})',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
