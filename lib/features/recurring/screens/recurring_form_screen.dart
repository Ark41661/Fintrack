import 'package:drift/drift.dart' hide Column;
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

class RecurringFormScreen extends ConsumerStatefulWidget {
  const RecurringFormScreen({super.key, this.recurringId});
  final String? recurringId;

  @override
  ConsumerState<RecurringFormScreen> createState() => _RecurringFormScreenState();
}

class _RecurringFormScreenState extends ConsumerState<RecurringFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  String _type = TransactionTypes.expense;
  String? _categoryId;
  String? _accountId;
  int _day = 1;
  bool _isActive = true;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.recurringId != null) {
      _loadExisting();
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadExisting() async {
    final r = await ref.read(databaseProvider).getRecurringById(widget.recurringId!);
    if (r == null || !mounted) return;
    setState(() {
      _nameCtrl.text = r.name;
      _amountCtrl.text = formatRupiahNoSymbol(r.amount);
      _type = r.type;
      _categoryId = r.categoryId;
      _accountId = r.accountId;
      _day = r.dayOfMonth;
      _isActive = r.isActive;
    });
  }

  double _parseAmount(String v) =>
      double.tryParse(v.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_accountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih rekening terlebih dahulu')),
      );
      return;
    }
    final amount = _parseAmount(_amountCtrl.text);
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nominal harus lebih dari 0')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final db = ref.read(databaseProvider);
      if (widget.recurringId == null) {
        await db.insertRecurring(RecurringTransactionsCompanion.insert(
          id: const Uuid().v4(),
          name: _nameCtrl.text.trim(),
          amount: amount,
          type: _type,
          categoryId: Value(_categoryId),
          accountId: _accountId!,
          dayOfMonth: _day,
          isActive: Value(_isActive),
          createdAt: DateTime.now(),
        ));
      } else {
        final existing = await db.getRecurringById(widget.recurringId!);
        if (existing != null) {
          await db.updateRecurring(existing.copyWith(
            name: _nameCtrl.text.trim(),
            amount: amount,
            type: _type,
            categoryId: Value(_categoryId),
            accountId: _accountId!,
            dayOfMonth: _day,
            isActive: _isActive,
          ));
        }
      }
      invalidateFinancialData(ref);
      if (mounted) {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.recurringId == null
                ? 'Tagihan rutin ditambahkan'
                : 'Tagihan rutin diperbarui'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.recurringId != null;
    final catsAsync = _type == TransactionTypes.income
        ? ref.watch(incomeCategoriesProvider)
        : ref.watch(expenseCategoriesProvider);
    final accsAsync = ref.watch(accountsProvider);

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        title: Text(
          isEdit ? 'Edit Transaksi Rutin' : 'Tambah Transaksi Rutin',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.royalBlue.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.royalBlue.withValues(alpha: 0.25)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 16, color: AppTheme.royalBlue),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Akan diingatkan H-7, H-0, dan jika terlambat di Beranda untuk pencatatan 1-tap.',
                      style: TextStyle(fontSize: 11, color: AppTheme.royalBlue, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Nama tagihan / pemasukan *',
                hintText: 'Contoh: Listrik PLN, Internet, Gaji Bulanan',
              ),
              validator: (v) => v == null || v.trim().isEmpty ? 'Wajib diisi' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amountCtrl,
              decoration: const InputDecoration(labelText: 'Nominal *', prefixText: 'Rp '),
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsFormatter()],
              validator: (v) => _parseAmount(v ?? '') <= 0 ? 'Nominal wajib > 0' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('rec_type_$_type'),
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Jenis'),
              items: const [
                DropdownMenuItem(value: TransactionTypes.expense, child: Text('Pengeluaran')),
                DropdownMenuItem(value: TransactionTypes.income, child: Text('Pemasukan')),
              ],
              onChanged: (v) => setState(() {
                final next = v ?? TransactionTypes.expense;
                if (next != _type) {
                  _type = next;
                  _categoryId = null;
                }
              }),
            ),
            const SizedBox(height: 12),
            catsAsync.when(
              data: (cats) {
                final validCat =
                    cats.any((c) => c.id == _categoryId) ? _categoryId : null;
                return DropdownButtonFormField<String>(
                  key: ValueKey('rec_cat_${_type}_$validCat'),
                  initialValue: validCat,
                  decoration: const InputDecoration(labelText: 'Kategori (opsional)'),
                  items: cats
                      .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) => setState(() => _categoryId = v),
                );
              },
              loading: () => const SizedBox(
                height: 50,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text('Error: $e'),
            ),
            const SizedBox(height: 12),
            accsAsync.when(
              data: (accs) {
                if (accs.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.amberBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            size: 16, color: AppTheme.amber),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Belum ada rekening. Tambah rekening dulu di Dompet.',
                            style: TextStyle(fontSize: 12, color: AppTheme.amberText),
                          ),
                        ),
                        TextButton(
                          onPressed: () => context.push('/accounts/new'),
                          child: const Text('Tambah'),
                        ),
                      ],
                    ),
                  );
                }
                final validAcc =
                    accs.any((a) => a.id == _accountId) ? _accountId : null;
                return DropdownButtonFormField<String>(
                  key: ValueKey('rec_acc_$validAcc'),
                  initialValue: validAcc,
                  decoration: const InputDecoration(labelText: 'Rekening sumber *'),
                  items: accs
                      .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (v) => setState(() => _accountId = v),
                  validator: (v) => v == null ? 'Pilih rekening' : null,
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('Error: $e'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              key: ValueKey('rec_day_$_day'),
              initialValue: _day,
              decoration: const InputDecoration(labelText: 'Tanggal jatuh tempo tiap bulan *'),
              items: List.generate(
                28,
                (i) => DropdownMenuItem(value: i + 1, child: Text('Tanggal ${i + 1}')),
              ),
              onChanged: (v) => setState(() => _day = v ?? 1),
            ),
            if (isEdit) ...[
              const SizedBox(height: 12),
              SwitchListTile(
                title: const Text('Aktifkan pengingat rutin'),
                value: _isActive,
                onChanged: (v) => setState(() => _isActive = v),
                contentPadding: EdgeInsets.zero,
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _loading ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.royalBlue,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _loading
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(isEdit ? 'Simpan Perubahan' : 'Tambah Transaksi Rutin'),
            ),
          ],
        ),
      ),
    );
  }
}
