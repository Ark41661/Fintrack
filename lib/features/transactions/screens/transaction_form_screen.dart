import 'package:collection/collection.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

double _parseAmount(String text) {
  // Support expressions like "15000+12000" from AmountInput
  final cleaned = text.trim();
  if (cleaned.isEmpty) return 0;
  // If contains +, evaluate sum
  if (cleaned.contains('+')) {
    double total = 0;
    for (final part in cleaned.split('+')) {
      final digits = part.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.isNotEmpty) total += double.tryParse(digits) ?? 0;
    }
    return total;
  }
  final digits = cleaned.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return 0;
  return double.tryParse(digits) ?? 0;
}

class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({
    super.key,
    this.initialType,
    this.templateAmount,
    this.templateCategoryId,
    this.templateAccountId,
    this.templateNote,
  });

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
  DateTime _date = DateTime.now();
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType ?? TransactionTypes.expense;
    if (widget.templateAmount != null) {
      _amountController.text = widget.templateAmount!.toStringAsFixed(0);
    }
    _categoryId = widget.templateCategoryId;
    _accountId = widget.templateAccountId;
    if (widget.templateNote != null) {
      _noteController.text = widget.templateNote!;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _feeController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _save() async {
    final amount = _parseAmount(_amountController.text);
    // --- Validasi dengan feedback (fix silent return yang bikin kesan "tidak bisa input") ---
    if (amount <= 0) {
      _showSnack('Nominal harus lebih dari 0');
      return;
    }
    if (_accountId == null) {
      _showSnack('Pilih rekening terlebih dahulu');
      return;
    }
    if (_type == TransactionTypes.transfer) {
      if (_toAccountId == null) {
        _showSnack('Pilih rekening tujuan untuk transfer');
        return;
      }
      if (_accountId == _toAccountId) {
        _showSnack('Rekening asal dan tujuan tidak boleh sama');
        return;
      }
    } else {
      if (_categoryId == null) {
        _showSnack('Pilih kategori');
        return;
      }
    }

    if (_type == TransactionTypes.expense) {
      final exceeds = await ref.read(transactionServiceProvider).wouldExceedFreeCash(
            accountId: _accountId!,
            amount: amount,
          );
      if (exceeds && mounted) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Peringatan'),
            content: const Text(
              'Peringatan: Saldo Uang Bebas tidak mencukupi, transaksi ini akan mengambil jatah Dana Terencana. Lanjutkan?',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lanjutkan')),
            ],
          ),
        );
        if (proceed != true) return;
      }
      // Budget pre-transaction alert (flow B)
      if (_categoryId != null) {
        final budgets = await ref.read(databaseProvider).getBudgetsForMonth(_date.month, _date.year);
        final b = budgets.where((x)=> x.categoryId==_categoryId).firstOrNull;
        if (b != null) {
          final spent = await ref.read(balanceCalculatorProvider).getCategorySpending(_categoryId!, _date.month, _date.year);
          final projected = spent + amount;
          final pct = b.amount>0 ? projected / b.amount * 100 : 0;
          final over = projected - b.amount;
          String? msg;
          if (pct>100) msg = '⚠️ Transaksi ini akan membuat anggaran ${_categoryId ?? 'kategori'} melebihi batas bulanan sebesar Rp ${over.toStringAsFixed(0).replaceAll(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), r'$1.')}!\nTerpakai ${pct.toStringAsFixed(0)}% (Overbudget)';
          else if (pct>=90) msg = 'Hampir habis! Sisa kuota tinggal sedikit lagi.\nTerpakai ${pct.toStringAsFixed(0)}% dari budget.';
          else if (pct>70) msg = 'Perhatian: Kuota budget sudah terpakai lebih dari 70%!\nTerpakai ${pct.toStringAsFixed(0)}%';
          if (msg!=null && mounted) {
            final proceed = await showDialog<bool>(
              context: context,
              builder: (ctx)=> AlertDialog(
                title: Text(pct>100? 'Overbudget!' : 'Peringatan Budget'),
                content: Text(msg!),
                actions: [TextButton(onPressed: ()=> Navigator.pop(ctx,false), child: const Text('Batal')), FilledButton(onPressed: ()=> Navigator.pop(ctx,true), child: const Text('Tetap Simpan'))],
              ),
            );
            if (proceed!=true) return;
          }
        }
      }
    }

    setState(() => _loading = true);
    final service = ref.read(transactionServiceProvider);

    try {
      switch (_type) {
        case TransactionTypes.income:
          await service.addIncome(
            accountId: _accountId!,
            amount: amount,
            categoryId: _categoryId!,
            date: _date,
            note: _noteController.text.trim(),
          );
        case TransactionTypes.expense:
          await service.addExpense(
            accountId: _accountId!,
            amount: amount,
            categoryId: _categoryId!,
            date: _date,
            note: _noteController.text.trim(),
          );
        case TransactionTypes.transfer:
          await service.addTransfer(
            fromAccountId: _accountId!,
            toAccountId: _toAccountId!,
            amount: amount,
            feeAmount: _parseAmount(_feeController.text),
            date: _date,
            note: _noteController.text.trim(),
          );
      }
      invalidateFinancialData(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transaksi berhasil disimpan')),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final expenseCats = ref.watch(expenseCategoriesProvider);
    final incomeCats = ref.watch(incomeCategoriesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Catat Transaksi')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: TransactionTypes.income, label: Text('Masuk')),
              ButtonSegment(value: TransactionTypes.expense, label: Text('Keluar')),
              ButtonSegment(value: TransactionTypes.transfer, label: Text('Transfer')),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(height: 16),
          AmountInput(controller: _amountController),
          const SizedBox(height: 16),
          accountsAsync.when(
            data: (accounts) {
              if (accounts.isEmpty) {
                return Card(
                  color: Colors.orange.shade50,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const Icon(Icons.account_balance_wallet_outlined, size: 32, color: Colors.orange),
                        const SizedBox(height: 8),
                        const Text(
                          'Belum ada rekening. Buat rekening dulu sebelum mencatat transaksi.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => context.push('/accounts/new'),
                          icon: const Icon(Icons.add),
                          label: const Text('Buat Rekening'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              // reset _toAccountId jika sudah tidak valid setelah ganti _accountId
              if (_toAccountId != null && !accounts.any((a) => a.id == _toAccountId && a.id != _accountId)) {
                // akan di-reset di next frame via dropdown validation
              }
              return DropdownButtonFormField<String>(
                value: accounts.any((a) => a.id == _accountId) ? _accountId : null,
                decoration: InputDecoration(
                  labelText: _type == TransactionTypes.transfer ? 'Rekening Asal *' : 'Rekening *',
                  prefixIcon: const Icon(Icons.wallet),
                ),
                items: accounts
                    .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                    .toList(),
                onChanged: (v) => setState(() {
                  _accountId = v;
                  // PRD: cegah rekening tujuan sama dengan asal
                  if (_toAccountId == v) _toAccountId = null;
                }),
              );
            },
            loading: () => const CircularProgressIndicator(),
            error: (e, _) => Text('Error: $e'),
          ),
          if (_type == TransactionTypes.transfer) ...[
            const SizedBox(height: 16),
            accountsAsync.when(
              data: (accounts) {
                final filtered = accounts.where((a) => a.id != _accountId).toList();
                return DropdownButtonFormField<String>(
                  value: filtered.any((a) => a.id == _toAccountId) ? _toAccountId : null,
                  decoration: const InputDecoration(
                    labelText: 'Rekening Tujuan *',
                    prefixIcon: Icon(Icons.arrow_forward),
                  ),
                  items: filtered
                      .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (v) => setState(() => _toAccountId = v),
                );
              },
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _feeController,
              decoration: const InputDecoration(
                labelText: 'Biaya Admin (opsional)',
                prefixText: 'Rp ',
                hintText: 'Contoh: 2500',
              ),
              keyboardType: TextInputType.number,
            ),
          ],
          if (_type != TransactionTypes.transfer) ...[
            const SizedBox(height: 16),
            (_type == TransactionTypes.income ? incomeCats : expenseCats).when(
              data: (cats) => DropdownButtonFormField<String>(
                value: cats.any((c) => c.id == _categoryId) ? _categoryId : null,
                decoration: const InputDecoration(
                  labelText: 'Kategori *',
                  prefixIcon: Icon(Icons.category),
                ),
                items: cats
                    .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                    .toList(),
                onChanged: (v) => setState(() => _categoryId = v),
              ),
              loading: () => const CircularProgressIndicator(),
              error: (e, _) => Text('Error: $e'),
            ),
          ],

          const SizedBox(height: 16),
          ListTile(
            title: const Text('Tanggal'),
            subtitle: Text('${_date.day}/${_date.month}/${_date.year}'),
            trailing: const Icon(Icons.calendar_today),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              if (picked != null) setState(() => _date = picked);
            },
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _noteController,
            decoration: const InputDecoration(labelText: 'Catatan'),
            maxLines: 2,
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _loading ? null : _save,
            child: _loading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Simpan Transaksi'),
          ),
        ],
      ),
    );
  }
}
