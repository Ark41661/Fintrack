import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/app_alert.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Future<void> showTransactionModal(
  BuildContext context,
  WidgetRef ref, {
  String initialType = TransactionTypes.expense,
  double? initialAmount,
  String? initialNote,
  String? initialAccountId,
  String? initialCategoryId,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TransactionModal(
      initialType: initialType,
      initialAmount: initialAmount,
      initialNote: initialNote,
      initialAccountId: initialAccountId,
      initialCategoryId: initialCategoryId,
    ),
  );
}

class _TransactionModal extends ConsumerStatefulWidget {
  const _TransactionModal({
    this.initialType = TransactionTypes.expense,
    this.initialAmount,
    this.initialNote,
    this.initialAccountId,
    this.initialCategoryId,
  });

  final String initialType;
  final double? initialAmount;
  final String? initialNote;
  final String? initialAccountId;
  final String? initialCategoryId;

  @override
  ConsumerState<_TransactionModal> createState() => _TransactionModalState();
}

class _TransactionModalState extends ConsumerState<_TransactionModal> {
  late String _type;
  final _amountCtrl = TextEditingController();
  final _feeCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String? _accId;
  String? _toAccId;
  String? _catId;
  String? _planId;
  DateTime _date = DateTime.now();
  bool _loading = false;
  bool _manualCatSelection = false;
  bool _autoCategorized = false;

  double get _amount => evaluateAmountExpression(_amountCtrl.text);
  double get _fee => evaluateAmountExpression(_feeCtrl.text);

  Color get _typeAccent => switch (_type) {
        TransactionTypes.income => AppTheme.emerald,
        TransactionTypes.transfer => AppTheme.sky,
        _ => AppTheme.rose,
      };

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    if (widget.initialAmount != null && widget.initialAmount! > 0) {
      _amountCtrl.text = formatRupiahNoSymbol(widget.initialAmount!);
    }
    if (widget.initialNote != null && widget.initialNote!.isNotEmpty) {
      _noteCtrl.text = widget.initialNote!;
    }
    _accId = widget.initialAccountId;
    _catId = widget.initialCategoryId;
    if (_catId != null) _manualCatSelection = true;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _feeCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _switchType(String nextType) {
    if (_type == nextType) return;
    setState(() {
      _type = nextType;
      _catId = null;
      _manualCatSelection = false;
      _autoCategorized = false;
      if (nextType != TransactionTypes.expense) {
        _planId = null;
      }
    });
  }

  void _onNoteChanged(String value) {
    if (_manualCatSelection || _type == TransactionTypes.transfer) return;
    final cats = _type == TransactionTypes.income
        ? (ref.read(incomeCategoriesProvider).valueOrNull ?? <Category>[])
        : (ref.read(expenseCategoriesProvider).valueOrNull ?? <Category>[]);
    final customRules = ref.read(categoryKeywordRulesProvider).valueOrNull ?? {};
    final recentTxs = ref.read(recentTransactionsProvider).valueOrNull ?? <Transaction>[];
    final suggested = ref.read(categoryIntelligenceServiceProvider).suggestCategory(
          note: value,
          categories: cats,
          txType: _type,
          customRules: customRules,
          recentHistory: recentTxs,
        );
    if (suggested != null && suggested.id != _catId) {
      setState(() {
        _catId = suggested.id;
        _autoCategorized = true;
      });
    }
  }

  Future<void> _save() async {
    if (_amount <= 0) {
      await showErrorAlert(
        context,
        title: 'Nominal Wajib',
        message: 'Mohon masukkan nominal transaksi lebih dari Rp 0.',
      );
      return;
    }
    if (_accId == null) {
      await showErrorAlert(
        context,
        title: 'Dompet Belum Dipilih',
        message: 'Mohon pilih dompet asal untuk transaksi.',
      );
      return;
    }
    if (_type != TransactionTypes.transfer && _catId == null) {
      await showErrorAlert(
        context,
        title: 'Kategori Belum Dipilih',
        message: 'Mohon pilih kategori transaksi terlebih dahulu.',
      );
      return;
    }
    if (_type == TransactionTypes.transfer) {
      if (_toAccId == null) {
        await showErrorAlert(
          context,
          title: 'Dompet Tujuan Kosong',
          message: 'Butuh minimal 2 dompet aktif untuk melakukan transfer.',
        );
        return;
      }
      if (_accId == _toAccId) {
        await showErrorAlert(
          context,
          title: 'Dompet Sama',
          message: 'Dompet tujuan tidak boleh sama dengan dompet asal.',
        );
        return;
      }
    }

    if (_type == TransactionTypes.expense) {
      final exceeds = await ref.read(transactionServiceProvider).wouldExceedFreeCash(
            accountId: _accId!,
            amount: _amount,
            planId: _planId,
          );
      if (exceeds && mounted) {
        final proceed = await showConfirmAlert(
          context,
          title: 'Uang Bebas Tidak Cukup',
          message:
              'Saldo Uang Bebas tidak mencukupi. Transaksi ini akan mengambil jatah Dana Rencana. Tetap lanjutkan?',
          confirmText: 'Lanjutkan',
          confirmColor: AppTheme.amber,
        );
        if (!proceed) return;
      }

      if (_catId != null) {
        final db = ref.read(databaseProvider);
        final budgets = await db.getBudgetsForMonth(_date.month, _date.year);
        final b = budgets.where((x) => x.categoryId == _catId).firstOrNull;
        if (b != null && b.amount > 0) {
          final cat = await db.getCategoryById(_catId!);
          final catName = cat?.name ?? 'kategori ini';
          final spent = await ref
              .read(balanceCalculatorProvider)
              .getCategorySpending(_catId!, _date.month, _date.year);
          final projected = spent + _amount;
          final pct = projected / b.amount * 100;
          String? msg;
          if (pct > 100) {
            msg =
                'Transaksi ini membuat anggaran $catName melebihi batas sebesar ${formatCurrency(projected - b.amount)} (${pct.toStringAsFixed(0)}%).';
          } else if (pct >= 90) {
            msg = 'Anggaran $catName hampir habis (${pct.toStringAsFixed(0)}% terpakai).';
          } else if (pct >= 70) {
            msg = 'Anggaran $catName sudah terpakai ${pct.toStringAsFixed(0)}%.';
          }
          if (msg != null && mounted) {
            final proceed = await showConfirmAlert(
              context,
              title: pct > 100 ? 'Melebihi Anggaran!' : 'Peringatan Anggaran',
              message: msg,
              confirmText: 'Tetap Simpan',
              confirmColor: pct > 100 ? AppTheme.rose : AppTheme.amber,
            );
            if (!proceed) return;
          }
        }
      }
    }

    setState(() => _loading = true);
    final note = _noteCtrl.text.trim();
    try {
      final svc = ref.read(transactionServiceProvider);
      if (_type == TransactionTypes.income) {
        await svc.addIncome(
          accountId: _accId!,
          amount: _amount,
          categoryId: _catId!,
          date: _date,
          note: note,
        );
      } else if (_type == TransactionTypes.expense) {
        await svc.addExpense(
          accountId: _accId!,
          amount: _amount,
          categoryId: _catId!,
          planId: _planId,
          date: _date,
          note: note,
        );
      } else {
        await svc.addTransfer(
          fromAccountId: _accId!,
          toAccountId: _toAccId!,
          amount: _amount,
          feeAmount: _fee,
          date: _date,
          note: note,
        );
      }

      if (_type != TransactionTypes.transfer && _catId != null && note.isNotEmpty) {
        await ref.read(categoryIntelligenceServiceProvider).learnFromNote(
              note: note,
              categoryId: _catId!,
            );
      }

      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Transaksi ${formatRupiah(_amount)} disimpan'),
            backgroundColor: AppTheme.emerald,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        await showErrorAlert(
          context,
          title: 'Gagal Menyimpan',
          message: e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final balancesMap = ref.watch(accountBalancesProvider).valueOrNull ?? {};
    final lockedMap = ref.watch(accountLockedAmountsProvider).valueOrNull ?? {};
    final expenseCats = ref.watch(expenseCategoriesProvider);
    final incomeCats = ref.watch(incomeCategoriesProvider);
    final plans = ref.watch(plansProvider).valueOrNull ?? <PlanAllocation>[];
    final spendablePlans = plans
        .where((p) =>
            (p.status == PlanStatus.active ||
                p.status == PlanStatus.funded ||
                p.status == PlanStatus.overdue) &&
            p.currentAmount > 0)
        .toList();

    final surface = AppTheme.surfaceCard(context);
    final subtle = AppTheme.subtleFill(context);
    final secondaryText = AppTheme.secondaryText(context);
    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    final isToday = _isSameDay(_date, now);
    final isYesterday = _isSameDay(_date, yesterday);

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      child: Column(
        children: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: secondaryText.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: _typeAccent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _type == TransactionTypes.income
                        ? LucideIcons.arrowDownLeft
                        : _type == TransactionTypes.transfer
                            ? LucideIcons.arrowLeftRight
                            : LucideIcons.arrowUpRight,
                    size: 16,
                    color: _typeAccent,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Catat Transaksi',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(LucideIcons.x, size: 19),
                  tooltip: 'Tutup',
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 14,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PillSegmentedBar<String>(
                    items: const [
                      (value: TransactionTypes.expense, label: 'Pengeluaran'),
                      (value: TransactionTypes.income, label: 'Pemasukan'),
                      (value: TransactionTypes.transfer, label: 'Transfer'),
                    ],
                    selected: _type,
                    onSelect: _switchType,
                  ),
                  const SizedBox(height: 14),
                  BigAmountField(controller: _amountCtrl),
                  const SizedBox(height: 8),
                  Center(
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final c in const [
                          ('+10rb', 10000),
                          ('+25rb', 25000),
                          ('+50rb', 50000),
                          ('+100rb', 100000),
                          ('+500rb', 500000),
                        ])
                          InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              final next = _amount + c.$2;
                              _amountCtrl.text = formatRupiahNoSymbol(next);
                              setState(() {});
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: _typeAccent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                c.$1,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: _typeAccent,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _type == TransactionTypes.transfer ? 'Dari Dompet Asal' : 'Pilih Dompet',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  accountsAsync.when(
                    data: (accs) {
                      if (accs.isEmpty) {
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: subtle,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Text('Buat dompet terlebih dahulu di tab Dompet.'),
                        );
                      }
                      final validAccId =
                          accs.any((a) => a.id == _accId) ? _accId : accs.first.id;
                      _accId = validAccId;
                      final others = accs.where((a) => a.id != _accId).toList();
                      if (_toAccId == null ||
                          _toAccId == _accId ||
                          !others.any((a) => a.id == _toAccId)) {
                        _toAccId = others.isNotEmpty ? others.first.id : null;
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 62,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: accs.length,
                              separatorBuilder: (_, _) => const SizedBox(width: 8),
                              itemBuilder: (_, idx) {
                                final a = accs[idx];
                                final sel = a.id == _accId;
                                final bal = balancesMap[a.id] ?? a.initialBalance;
                                final free = (bal - (lockedMap[a.id] ?? 0))
                                    .clamp(0.0, double.infinity)
                                    .toDouble();
                                final col = Color(a.color);
                                return InkWell(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _accId = a.id;
                                      if (_toAccId == a.id) {
                                        final nextOthers =
                                            accs.where((x) => x.id != a.id).toList();
                                        _toAccId = nextOthers.isNotEmpty
                                            ? nextOthers.first.id
                                            : null;
                                      }
                                    });
                                  },
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: sel ? col : subtle,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(LucideIcons.wallet,
                                                size: 13, color: sel ? Colors.white : col),
                                            const SizedBox(width: 5),
                                            Text(
                                              a.name,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                                color: sel
                                                    ? Colors.white
                                                    : AppTheme.primaryText(context),
                                              ),
                                            ),
                                          ],
                                        ),
                                        Text(
                                          formatCompactCurrency(free),
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: sel
                                                ? Colors.white.withValues(alpha: 0.85)
                                                : secondaryText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          if (_type == TransactionTypes.transfer) ...[
                            const SizedBox(height: 12),
                            const Text('Ke Dompet Tujuan',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 8),
                            if (others.isEmpty)
                              Text(
                                'Tambahkan minimal 2 dompet untuk transfer.',
                                style: TextStyle(fontSize: 11, color: secondaryText),
                              )
                            else
                              SizedBox(
                                height: 54,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: others.length,
                                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                                  itemBuilder: (_, idx) {
                                    final a = others[idx];
                                    final sel = a.id == _toAccId;
                                    final col = Color(a.color);
                                    return InkWell(
                                      onTap: () => setState(() => _toAccId = a.id),
                                      borderRadius: BorderRadius.circular(14),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: sel ? col : subtle,
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                        child: Text(
                                          a.name,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: sel
                                                ? Colors.white
                                                : AppTheme.primaryText(context),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _feeCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [ThousandsFormatter()],
                              decoration: const InputDecoration(
                                labelText: 'Biaya Admin Transfer (Opsional)',
                                prefixText: 'Rp ',
                                hintText: '0',
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Text('Error: $e'),
                  ),
                  if (_type == TransactionTypes.expense && spendablePlans.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      key: ValueKey('modal_plan_$_planId'),
                      initialValue: _planId,
                      decoration: const InputDecoration(
                        labelText: 'Ambil dari Kantong Rencana (Opsional)',
                        prefixIcon: Icon(LucideIcons.piggyBank, size: 17),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Uang Bebas (Bukan Rencana)', style: TextStyle(fontSize: 12)),
                        ),
                        ...spendablePlans.map(
                          (p) => DropdownMenuItem<String?>(
                            value: p.id,
                            child: Text(
                              '${p.name} (Tersedia: ${formatRupiah(p.currentAmount)})',
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: (v) => setState(() => _planId = v),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text(
                    'Catatan (Auto-Deteksi & Auto-Learn)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _noteCtrl,
                    onChanged: _onNoteChanged,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Contoh: Kebab, Kopi Kenangan, Bensin, Token PLN...',
                      prefixIcon: Icon(LucideIcons.fileText, size: 17),
                    ),
                  ),
                  if (_type != TransactionTypes.transfer) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Text('Kategori',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                        if (_autoCategorized) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppTheme.emerald.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(LucideIcons.sparkles, size: 10, color: AppTheme.emerald),
                                SizedBox(width: 3),
                                Text(
                                  'Auto-kategori',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.emerald,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    (_type == TransactionTypes.income ? incomeCats : expenseCats).when(
                      data: (cats) {
                        if (cats.isEmpty) return const Text('Tidak ada kategori');
                        if (_catId == null || !cats.any((c) => c.id == _catId)) {
                          _catId = cats.first.id;
                        }
                        return GridView.count(
                          crossAxisCount: 3,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 1.6,
                          children: cats.map((cat) {
                            final sel = _catId == cat.id;
                            final col = Color(cat.color);
                            return InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _catId = cat.id;
                                  _manualCatSelection = true;
                                  _autoCategorized = false;
                                });
                              },
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: sel ? col : subtle,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    CategoryIconView(
                                      iconName: cat.icon,
                                      size: 18,
                                      color: sel ? Colors.white : col,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      cat.name,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: sel
                                            ? Colors.white
                                            : AppTheme.primaryText(context),
                                      ),
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        );
                      },
                      loading: () => const Center(child: CircularProgressIndicator()),
                      error: (e, _) => Text('Error: $e'),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text('Tanggal',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Hari Ini', style: TextStyle(fontSize: 11.5)),
                        selected: isToday,
                        onSelected: (_) => setState(() => _date = DateTime.now()),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Kemarin', style: TextStyle(fontSize: 11.5)),
                        selected: isYesterday,
                        onSelected: (_) => setState(() => _date = yesterday),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: InkWell(
                          onTap: () async {
                            final d = await showDatePicker(
                              context: context,
                              initialDate: _date,
                              firstDate: DateTime(2020),
                              lastDate: DateTime.now().add(const Duration(days: 365)),
                            );
                            if (d != null) setState(() => _date = d);
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            decoration: BoxDecoration(
                              color: subtle,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(LucideIcons.calendar, size: 13, color: secondaryText),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    date_util.formatDate(_date),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _loading ? null : _save,
                      icon: _loading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(LucideIcons.check, size: 17),
                      label: const Text('Simpan Transaksi'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
