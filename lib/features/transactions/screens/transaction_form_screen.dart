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
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({
    super.key,
    this.transactionId,
    this.initialType,
    this.templateAmount,
    this.templateCategoryId,
    this.templateAccountId,
    this.templateNote,
  });

  final String? transactionId;
  final String? initialType;
  final double? templateAmount;
  final String? templateCategoryId;
  final String? templateAccountId;
  final String? templateNote;

  @override
  ConsumerState<TransactionFormScreen> createState() =>
      _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  late String _type;
  final _amountController = TextEditingController();
  final _feeController = TextEditingController();
  final _noteController = TextEditingController();
  String? _accountId;
  String? _toAccountId;
  String? _categoryId;
  String? _planId;
  DateTime _date = DateTime.now();
  bool _loading = false;
  bool _loadingExisting = false;
  bool _manualCatSelection = false;
  bool _autoCategorized = false;

  bool get _isEdit => widget.transactionId != null;

  double get _amount => evaluateAmountExpression(_amountController.text);
  double get _fee => evaluateAmountExpression(_feeController.text);

  Color get _typeAccent => switch (_type) {
        TransactionTypes.income => AppTheme.emerald,
        TransactionTypes.transfer => AppTheme.sky,
        _ => AppTheme.rose,
      };

  @override
  void initState() {
    super.initState();
    _type = widget.initialType ?? TransactionTypes.expense;
    if (widget.templateAmount != null) {
      _amountController.text = formatRupiahNoSymbol(widget.templateAmount!);
    }
    _categoryId = widget.templateCategoryId;
    if (_categoryId != null) _manualCatSelection = true;
    _accountId = widget.templateAccountId;
    if (widget.templateNote != null) {
      _noteController.text = widget.templateNote!;
    }
    if (_isEdit) {
      _manualCatSelection = true;
      _loadExisting();
    }
  }

  Future<void> _loadExisting() async {
    setState(() => _loadingExisting = true);
    try {
      final tx = await ref.read(databaseProvider).getTransactionById(widget.transactionId!);
      if (tx != null && mounted) {
        setState(() {
          _type = tx.type == TransactionTypes.adjustment
              ? TransactionTypes.expense
              : tx.type;
          _amountController.text = formatRupiahNoSymbol(tx.amount.abs());
          if (tx.feeAmount > 0) {
            _feeController.text = formatRupiahNoSymbol(tx.feeAmount);
          }
          _accountId = tx.accountId;
          _toAccountId = tx.toAccountId;
          _categoryId = tx.categoryId;
          _planId = tx.planId;
          _date = tx.date;
          _noteController.text = tx.note;
        });
      }
    } finally {
      if (mounted) setState(() => _loadingExisting = false);
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _feeController.dispose();
    _noteController.dispose();
    super.dispose();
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
    if (suggested != null && suggested.id != _categoryId) {
      setState(() {
        _categoryId = suggested.id;
        _autoCategorized = true;
      });
    }
  }

  Future<void> _save() async {
    final amount = _amount;
    if (amount <= 0) {
      await showErrorAlert(
        context,
        title: 'Nominal Wajib',
        message: 'Masukkan nominal transaksi lebih dari Rp 0.',
      );
      return;
    }
    if (_accountId == null) {
      await showErrorAlert(
        context,
        title: 'Dompet Belum Dipilih',
        message: 'Pilih dompet asal terlebih dahulu.',
      );
      return;
    }
    if (_type == TransactionTypes.transfer) {
      if (_toAccountId == null) {
        await showErrorAlert(
          context,
          title: 'Dompet Tujuan Kosong',
          message: 'Pilih dompet tujuan untuk transfer.',
        );
        return;
      }
      if (_accountId == _toAccountId) {
        await showErrorAlert(
          context,
          title: 'Dompet Sama',
          message: 'Dompet asal dan tujuan tidak boleh sama.',
        );
        return;
      }
    } else if (_categoryId == null) {
      await showErrorAlert(
        context,
        title: 'Kategori Belum Dipilih',
        message: 'Pilih kategori transaksi terlebih dahulu.',
      );
      return;
    }

    if (!_isEdit && _type == TransactionTypes.expense) {
      final exceeds = await ref.read(transactionServiceProvider).wouldExceedFreeCash(
            accountId: _accountId!,
            amount: amount,
            planId: _planId,
          );
      if (exceeds && mounted) {
        final proceed = await showConfirmAlert(
          context,
          title: 'Uang Bebas Tidak Cukup',
          message:
              'Saldo Uang Bebas tidak mencukupi. Transaksi ini akan mengambil jatah Dana Rencana. Lanjutkan?',
          confirmText: 'Lanjutkan',
          confirmColor: AppTheme.amber,
        );
        if (!proceed) return;
      }

      if (_categoryId != null) {
        final db = ref.read(databaseProvider);
        final budgets = await db.getBudgetsForMonth(_date.month, _date.year);
        final b = budgets.where((x) => x.categoryId == _categoryId).firstOrNull;
        if (b != null && b.amount > 0) {
          final cat = await db.getCategoryById(_categoryId!);
          final catName = cat?.name ?? 'kategori ini';
          final spent = await ref
              .read(balanceCalculatorProvider)
              .getCategorySpending(_categoryId!, _date.month, _date.year);
          final projected = spent + amount;
          final pct = projected / b.amount * 100;
          String? msg;
          if (pct > 100) {
            msg =
                'Transaksi ini membuat anggaran $catName melebihi batas sebesar ${formatCurrency(projected - b.amount)} (${pct.toStringAsFixed(0)}%).';
          } else if (pct >= 90) {
            msg = 'Anggaran $catName hampir habis (${pct.toStringAsFixed(0)}% terpakai).';
          } else if (pct > 70) {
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
    final service = ref.read(transactionServiceProvider);
    final note = _noteController.text.trim();

    try {
      if (_isEdit) {
        await service.updateTransaction(
          transactionId: widget.transactionId!,
          type: _type,
          accountId: _accountId!,
          toAccountId: _toAccountId,
          categoryId: _categoryId,
          amount: amount,
          feeAmount: _fee,
          date: _date,
          note: note,
        );
      } else {
        switch (_type) {
          case TransactionTypes.income:
            await service.addIncome(
              accountId: _accountId!,
              amount: amount,
              categoryId: _categoryId!,
              date: _date,
              note: note,
            );
          case TransactionTypes.expense:
            await service.addExpense(
              accountId: _accountId!,
              amount: amount,
              categoryId: _categoryId!,
              planId: _planId,
              date: _date,
              note: note,
            );
          case TransactionTypes.transfer:
            await service.addTransfer(
              fromAccountId: _accountId!,
              toAccountId: _toAccountId!,
              amount: amount,
              feeAmount: _fee,
              date: _date,
              note: note,
            );
        }
      }

      if (_type != TransactionTypes.transfer && _categoryId != null && note.isNotEmpty) {
        await ref.read(categoryIntelligenceServiceProvider).learnFromNote(
              note: note,
              categoryId: _categoryId!,
            );
      }

      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEdit
                ? 'Perubahan transaksi disimpan'
                : 'Transaksi ${formatRupiah(amount)} disimpan'),
            backgroundColor: AppTheme.emerald,
          ),
        );
        context.pop();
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

    final secondary = AppTheme.secondaryText(context);
    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    final isToday = _isSameDay(_date, now);
    final isYesterday = _isSameDay(_date, yesterday);

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Transaksi' : 'Catat Transaksi'),
      ),
      body: _loadingExisting
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
              children: [
                PillSegmentedBar<String>(
                  items: const [
                    (value: TransactionTypes.expense, label: 'Pengeluaran'),
                    (value: TransactionTypes.income, label: 'Pemasukan'),
                    (value: TransactionTypes.transfer, label: 'Transfer'),
                  ],
                  selected: _type,
                  onSelect: (next) {
                    if (_type == next) return;
                    setState(() {
                      _type = next;
                      _categoryId = null;
                      _manualCatSelection = false;
                      _autoCategorized = false;
                      if (_type != TransactionTypes.expense) _planId = null;
                    });
                  },
                ),
                const SizedBox(height: 16),

                // Hero Amount Card + Quick Chips
                ObsidianCard(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                  child: Column(
                    children: [
                      Text(
                        'Nominal ${_type == TransactionTypes.income ? 'Pemasukan' : _type == TransactionTypes.transfer ? 'Transfer' : 'Pengeluaran'}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _typeAccent,
                        ),
                      ),
                      const SizedBox(height: 6),
                      BigAmountField(controller: _amountController),
                      const SizedBox(height: 10),
                      Wrap(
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
                                _amountController.text = formatRupiahNoSymbol(next);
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
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Horizontal Visual Wallet Selector
                Text(
                  _type == TransactionTypes.transfer ? 'Dari Dompet Asal' : 'Pilih Dompet',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                accountsAsync.when(
                  data: (accounts) {
                    if (accounts.isEmpty) {
                      return ObsidianCard(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          children: [
                            Icon(LucideIcons.wallet, size: 28, color: secondary),
                            const SizedBox(height: 8),
                            const Text(
                              'Belum ada dompet aktif.',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              onPressed: () => context.push('/accounts/new'),
                              icon: const Icon(LucideIcons.plus, size: 16),
                              label: const Text('Buat Dompet'),
                            ),
                          ],
                        ),
                      );
                    }
                    final validAcc = accounts.any((a) => a.id == _accountId)
                        ? _accountId
                        : accounts.first.id;
                    _accountId = validAcc;
                    final others = accounts.where((a) => a.id != _accountId).toList();
                    if (_type == TransactionTypes.transfer &&
                        (_toAccountId == null ||
                            _toAccountId == _accountId ||
                            !others.any((a) => a.id == _toAccountId))) {
                      _toAccountId = others.isNotEmpty ? others.first.id : null;
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _WalletChipStrip(
                          accounts: accounts,
                          selectedId: _accountId,
                          balancesMap: balancesMap,
                          lockedMap: lockedMap,
                          onSelect: (id) {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _accountId = id;
                              if (_toAccountId == id) {
                                final nextOthers =
                                    accounts.where((a) => a.id != id).toList();
                                _toAccountId =
                                    nextOthers.isNotEmpty ? nextOthers.first.id : null;
                              }
                            });
                          },
                        ),
                        if (_type == TransactionTypes.transfer) ...[
                          const SizedBox(height: 14),
                          const Text(
                            'Ke Dompet Tujuan',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 8),
                          if (others.isEmpty)
                            Text(
                              'Tambahkan minimal 2 dompet untuk melakukan transfer.',
                              style: TextStyle(fontSize: 12, color: secondary),
                            )
                          else
                            _WalletChipStrip(
                              accounts: others,
                              selectedId: _toAccountId,
                              balancesMap: balancesMap,
                              lockedMap: lockedMap,
                              onSelect: (id) {
                                HapticFeedback.selectionClick();
                                setState(() => _toAccountId = id);
                              },
                            ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _feeController,
                            decoration: const InputDecoration(
                              labelText: 'Biaya Admin Transfer (Opsional)',
                              prefixText: 'Rp ',
                              hintText: 'Contoh: 2.500',
                            ),
                            keyboardType: TextInputType.number,
                            inputFormatters: [ThousandsFormatter()],
                          ),
                        ],
                      ],
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Text('Error: $e'),
                ),

                if (!_isEdit &&
                    _type == TransactionTypes.expense &&
                    spendablePlans.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String?>(
                    key: ValueKey('form_plan_$_planId'),
                    initialValue: _planId,
                    decoration: const InputDecoration(
                      labelText: 'Ambil dari Kantong Rencana (Opsional)',
                      prefixIcon: Icon(LucideIcons.piggyBank, size: 17),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Uang Bebas (Bukan Rencana)', style: TextStyle(fontSize: 13)),
                      ),
                      ...spendablePlans.map(
                        (p) => DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text(
                            '${p.name} (${formatRupiah(p.currentAmount)})',
                            style: const TextStyle(fontSize: 13),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _planId = v),
                  ),
                ],

                // Note Field BEFORE Category so auto-categorization feels immediate!
                const SizedBox(height: 16),
                const Text(
                  'Catatan Transaksi',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _noteController,
                  onChanged: _onNoteChanged,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Contoh: Kebab, Kopi Kenangan, Bensin, Gaji...',
                    prefixIcon: Icon(LucideIcons.fileText, size: 17),
                  ),
                ),

                if (_type != TransactionTypes.transfer) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Text(
                        'Kategori',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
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
                                'Auto-deteksi',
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
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () => context.push('/settings/categories'),
                        icon: const Icon(LucideIcons.plus, size: 13),
                        label: const Text('Kelola', style: TextStyle(fontSize: 11)),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: Size.zero,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  (_type == TransactionTypes.income ? incomeCats : expenseCats).when(
                    data: (cats) {
                      if (cats.isEmpty) {
                        return const Text('Belum ada kategori aktif.');
                      }
                      if (_categoryId == null || !cats.any((c) => c.id == _categoryId)) {
                        _categoryId = cats.first.id;
                      }
                      return GridView.count(
                        crossAxisCount: 3,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 1.55,
                        children: cats.map((cat) {
                          final sel = _categoryId == cat.id;
                          final col = Color(cat.color);
                          return InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _categoryId = cat.id;
                                _manualCatSelection = true;
                                _autoCategorized = false;
                              });
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                              decoration: BoxDecoration(
                                color: sel ? col : AppTheme.surfaceCard(context),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: sel ? col : AppTheme.hairline(context),
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  CategoryIconView(
                                    iconName: cat.icon,
                                    size: 19,
                                    color: sel ? Colors.white : col,
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    cat.name,
                                    style: TextStyle(
                                      fontSize: 11,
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

                // Quick Date Chips
                const SizedBox(height: 16),
                const Text(
                  'Tanggal',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Hari Ini', style: TextStyle(fontSize: 12)),
                      selected: isToday,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _date = DateTime.now());
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Kemarin', style: TextStyle(fontSize: 12)),
                      selected: isYesterday,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _date = yesterday);
                      },
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _date,
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (picked != null) setState(() => _date = picked);
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: (!isToday && !isYesterday)
                                ? AppTheme.accentPrimary(context)
                                : AppTheme.surfaceCard(context),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.hairline(context)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                LucideIcons.calendar,
                                size: 14,
                                color: (!isToday && !isYesterday)
                                    ? AppTheme.accentOnPrimary(context)
                                    : secondary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  date_util.formatDate(_date),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: (!isToday && !isYesterday)
                                        ? AppTheme.accentOnPrimary(context)
                                        : AppTheme.primaryText(context),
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
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _save,
                    icon: _loading
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(LucideIcons.check, size: 18),
                    label: Text(_isEdit ? 'Simpan Perubahan' : 'Simpan Transaksi'),
                  ),
                ),
              ],
            ),
    );
  }
}

class _WalletChipStrip extends StatelessWidget {
  const _WalletChipStrip({
    required this.accounts,
    required this.selectedId,
    required this.balancesMap,
    required this.lockedMap,
    required this.onSelect,
  });

  final List<Account> accounts;
  final String? selectedId;
  final Map<String, double> balancesMap;
  final Map<String, double> lockedMap;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.secondaryText(context);
    return SizedBox(
      height: 66,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: accounts.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, idx) {
          final acc = accounts[idx];
          final sel = acc.id == selectedId;
          final bal = balancesMap[acc.id] ?? acc.initialBalance;
          final free = (bal - (lockedMap[acc.id] ?? 0)).clamp(0.0, double.infinity).toDouble();
          final col = Color(acc.color);

          return InkWell(
            onTap: () => onSelect(acc.id),
            borderRadius: BorderRadius.circular(16),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: sel ? col : AppTheme.surfaceCard(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: sel ? col : AppTheme.hairline(context),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.wallet,
                        size: 14,
                        color: sel ? Colors.white : col,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        acc.name,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: sel ? Colors.white : AppTheme.primaryText(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Bebas ${formatCompactCurrency(free)}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: sel ? Colors.white.withValues(alpha: 0.85) : secondary,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
