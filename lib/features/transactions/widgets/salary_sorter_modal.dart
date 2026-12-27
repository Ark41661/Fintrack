import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/app_alert.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showSalarySorterModal(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _SalarySorterModal(),
  );
}

class _SalarySorterModal extends ConsumerStatefulWidget {
  const _SalarySorterModal();

  @override
  ConsumerState<_SalarySorterModal> createState() => _SalarySorterModalState();
}

class _SalarySorterModalState extends ConsumerState<_SalarySorterModal> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController(text: 'Gaji Bulanan');
  String? _accountId;
  String? _categoryId;
  final Map<String, double> _splitPercent = {};
  bool _loading = false;

  double get _totalIncome => evaluateAmountExpression(_amountCtrl.text);

  double get _totalPercent =>
      _splitPercent.values.fold<double>(0, (s, p) => s + p);

  double get _totalAllocated => (_totalIncome * _totalPercent / 100).roundToDouble();

  double get _remainingSafe => (_totalIncome - _totalAllocated).clamp(0, double.infinity);

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _applyPreset(List<PlanAllocation> activePlans, double totalAllocPct) {
    HapticFeedback.lightImpact();
    if (activePlans.isEmpty) return;
    final perPlan = (totalAllocPct / activePlans.length).floorToDouble();
    setState(() {
      _splitPercent.clear();
      for (final p in activePlans) {
        _splitPercent[p.id] = perPlan;
      }
    });
  }

  Future<void> _submit(List<PlanAllocation> activePlans) async {
    if (_totalIncome <= 0) {
      await showErrorAlert(
        context,
        title: 'Nominal Wajib',
        message: 'Masukkan nominal pemasukan/gaji terlebih dahulu.',
      );
      return;
    }
    if (_accountId == null) {
      await showErrorAlert(
        context,
        title: 'Rekening Kosong',
        message: 'Pilih rekening tujuan pemasukan.',
      );
      return;
    }
    if (_categoryId == null) {
      await showErrorAlert(
        context,
        title: 'Kategori Kosong',
        message: 'Pilih kategori pemasukan.',
      );
      return;
    }
    if (_totalPercent > 100.01) {
      await showErrorAlert(
        context,
        title: 'Persentase Melebihi 100%',
        message: 'Total pembagian ke rencana tidak boleh melebihi 100% pemasukan.',
      );
      return;
    }

    setState(() => _loading = true);
    try {
      final splits = <({String planId, double amount})>[];
      for (final p in activePlans) {
        final pct = _splitPercent[p.id] ?? 0;
        if (pct > 0) {
          final amt = (_totalIncome * pct / 100).roundToDouble();
          if (amt > 0) {
            splits.add((planId: p.id, amount: amt));
          }
        }
      }

      await ref.read(transactionServiceProvider).addIncomeWithSplit(
            accountId: _accountId!,
            totalAmount: _totalIncome,
            categoryId: _categoryId!,
            date: DateTime.now(),
            note: _noteCtrl.text.trim(),
            splits: splits,
          );
      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Pemasukan ${formatRupiah(_totalIncome)} dicatat & ${formatRupiah(_totalAllocated)} dialokasikan ke ${splits.length} rencana',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        await showErrorAlert(
          context,
          title: 'Gagal Membagi Pemasukan',
          message: e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final incomeCatsAsync = ref.watch(incomeCategoriesProvider);
    final plans = ref.watch(plansProvider).valueOrNull ?? <PlanAllocation>[];
    final activePlans = plans
        .where((p) =>
            p.status == PlanStatus.active ||
            p.status == PlanStatus.funded ||
            p.status == PlanStatus.overdue)
        .toList();

    final surface = AppTheme.surfaceCard(context);
    final subtle = AppTheme.subtleFill(context);
    final secondary = AppTheme.secondaryText(context);

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      decoration: BoxDecoration(
        color: surface,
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
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.emerald.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.call_split_rounded, size: 18, color: AppTheme.emerald),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Bagi Gaji Otomatis',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Catat pemasukan & langsung kunci ke kantong rencana',
                        style: TextStyle(fontSize: 11, color: secondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              children: [
                Center(
                  child: Text(
                    'Total Pemasukan / Gaji',
                    style: TextStyle(fontSize: 12, color: secondary, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 4),
                BigAmountField(
                  controller: _amountCtrl,
                  showCalculatorBar: false,
                ),
                const SizedBox(height: 14),
                accountsAsync.when(
                  data: (accs) {
                    if (accs.isEmpty) {
                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: subtle,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Text('Buat rekening terlebih dahulu sebelum membagi gaji.'),
                      );
                    }
                    _accountId ??= accs.first.id;
                    return DropdownButtonFormField<String>(
                      key: ValueKey('split_acc_$_accountId'),
                      initialValue: _accountId,
                      decoration: const InputDecoration(
                        labelText: 'Masuk ke Rekening',
                        prefixIcon: Icon(Icons.account_balance_wallet_outlined, size: 18),
                      ),
                      items: accs
                          .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                          .toList(),
                      onChanged: (v) => setState(() => _accountId = v),
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Text('Error: $e'),
                ),
                const SizedBox(height: 12),
                incomeCatsAsync.when(
                  data: (cats) {
                    if (cats.isEmpty) return const SizedBox.shrink();
                    _categoryId ??= cats.first.id;
                    return DropdownButtonFormField<String>(
                      key: ValueKey('split_cat_$_categoryId'),
                      initialValue: _categoryId,
                      decoration: const InputDecoration(
                        labelText: 'Kategori Pemasukan',
                        prefixIcon: Icon(Icons.category_outlined, size: 18),
                      ),
                      items: cats
                          .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                          .toList(),
                      onChanged: (v) => setState(() => _categoryId = v),
                    );
                  },
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan',
                    prefixIcon: Icon(Icons.edit_note_rounded, size: 18),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Text(
                      'Alokasi ke Kantong Rencana',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                    const Spacer(),
                    if (activePlans.isNotEmpty) ...[
                      _PresetChip(
                        label: '20% Tabung',
                        onTap: () => _applyPreset(activePlans, 20),
                      ),
                      const SizedBox(width: 6),
                      _PresetChip(
                        label: '30% Tabung',
                        onTap: () => _applyPreset(activePlans, 30),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                if (activePlans.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: subtle,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      'Belum ada rencana aktif. Seluruh pemasukan akan masuk ke Saldo Bebas (Safe-to-Spend).',
                      style: TextStyle(fontSize: 12, color: secondary),
                    ),
                  )
                else
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _amountCtrl,
                    builder: (context, _, _) {
                      return Column(
                        children: activePlans.map((plan) {
                          final pct = _splitPercent[plan.id] ?? 0;
                          final allocRp = (_totalIncome * pct / 100).roundToDouble();
                          final maxSlider = (100 - (_totalPercent - pct)).clamp(0.0, 100.0);

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                            decoration: BoxDecoration(
                              color: subtle,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        plan.name,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      '${pct.round()}% • ${formatCurrency(allocRp)}',
                                      style: AppTheme.moneyStyle(
                                        context,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: pct > 0 ? AppTheme.emerald : secondary,
                                      ),
                                    ),
                                  ],
                                ),
                                Slider(
                                  value: pct.clamp(0, maxSlider),
                                  min: 0,
                                  max: maxSlider > 0 ? maxSlider : 1,
                                  divisions: maxSlider >= 5 ? (maxSlider / 5).round() : null,
                                  activeColor: AppTheme.emerald,
                                  onChanged: maxSlider <= 0
                                      ? null
                                      : (v) {
                                          setState(() => _splitPercent[plan.id] = v.roundToDouble());
                                        },
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                const SizedBox(height: 12),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _amountCtrl,
                  builder: (context, _, _) {
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.obsidian,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Masuk ke Rencana',
                                style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${formatCurrency(_totalAllocated)} (${_totalPercent.round()}%)',
                                style: const TextStyle(
                                  fontFamily: AppTheme.fontFamily,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.amberBright,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text(
                                'Jadi Saldo Bebas',
                                style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                formatCurrency(_remainingSafe),
                                style: const TextStyle(
                                  fontFamily: AppTheme.fontFamily,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.emeraldBright,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _loading ? null : () => _submit(activePlans),
                    icon: _loading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Simpan & Bagi Dana Sekarang'),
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

class _PresetChip extends StatelessWidget {
  const _PresetChip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppTheme.emerald.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppTheme.emerald,
          ),
        ),
      ),
    );
  }
}
