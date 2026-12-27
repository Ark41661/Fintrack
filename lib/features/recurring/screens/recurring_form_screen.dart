import 'package:drift/drift.dart' hide Column;
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_accountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih dompet terlebih dahulu')),
      );
      return;
    }
    final amount = evaluateAmountExpression(_amountCtrl.text);
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nominal harus lebih dari Rp 0')),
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
      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (mounted) {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.recurringId == null
                ? 'Tagihan rutin ditambahkan'
                : 'Tagihan rutin diperbarui'),
            backgroundColor: AppTheme.emerald,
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
        title: Text(isEdit ? 'Edit Tagihan Rutin' : 'Tambah Tagihan Rutin'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            ObsidianCard(
              color: AppTheme.sky.withValues(alpha: 0.10),
              padding: const EdgeInsets.all(14),
              child: const Row(
                children: [
                  Icon(LucideIcons.repeat, size: 17, color: AppTheme.sky),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Tagihan pengeluaran rutin otomatis diamankan di Safe-to-Spend & diingatkan di Beranda.',
                      style: TextStyle(fontSize: 11.5, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            PillSegmentedBar<String>(
              items: const [
                (value: TransactionTypes.expense, label: 'Pengeluaran'),
                (value: TransactionTypes.income, label: 'Pemasukan'),
              ],
              selected: _type,
              onSelect: (next) {
                if (next == _type) return;
                setState(() {
                  _type = next;
                  _categoryId = null;
                });
              },
            ),
            const SizedBox(height: 14),
            ObsidianCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  TextFormField(
                    controller: _nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nama Tagihan / Pemasukan *',
                      hintText: 'Contoh: Listrik PLN, Wi-Fi, Kos, Gaji',
                      prefixIcon: Icon(LucideIcons.fileText, size: 17),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Wajib diisi' : null,
                  ),
                  const SizedBox(height: 14),
                  BigAmountField(controller: _amountCtrl),
                ],
              ),
            ),
            const SizedBox(height: 14),
            catsAsync.when(
              data: (cats) {
                final validCat =
                    cats.any((c) => c.id == _categoryId) ? _categoryId : null;
                return DropdownButtonFormField<String>(
                  key: ValueKey('rec_cat_${_type}_$validCat'),
                  initialValue: validCat,
                  decoration: const InputDecoration(
                    labelText: 'Kategori (opsional)',
                    prefixIcon: Icon(LucideIcons.tag, size: 17),
                  ),
                  items: cats
                      .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) => setState(() => _categoryId = v),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('Error: $e'),
            ),
            const SizedBox(height: 12),
            accsAsync.when(
              data: (accs) {
                if (accs.isEmpty) {
                  return ObsidianCard(
                    color: AppTheme.amber.withValues(alpha: 0.12),
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.triangleAlert,
                            size: 17, color: AppTheme.amber),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text('Belum ada dompet aktif.',
                              style: TextStyle(fontSize: 12)),
                        ),
                        TextButton(
                          onPressed: () => context.push('/accounts/new'),
                          child: const Text('Tambah'),
                        ),
                      ],
                    ),
                  );
                }
                final validAcc = accs.any((a) => a.id == _accountId)
                    ? _accountId
                    : accs.first.id;
                _accountId = validAcc;
                return DropdownButtonFormField<String>(
                  key: ValueKey('rec_acc_$validAcc'),
                  initialValue: validAcc,
                  decoration: const InputDecoration(
                    labelText: 'Dompet Sumber *',
                    prefixIcon: Icon(LucideIcons.wallet, size: 17),
                  ),
                  items: accs
                      .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (v) => setState(() => _accountId = v),
                  validator: (v) => v == null ? 'Pilih dompet' : null,
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('Error: $e'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              key: ValueKey('rec_day_$_day'),
              initialValue: _day,
              decoration: const InputDecoration(
                labelText: 'Tanggal Jatuh Tempo Tiap Bulan *',
                prefixIcon: Icon(LucideIcons.calendar, size: 17),
              ),
              items: List.generate(
                28,
                (i) => DropdownMenuItem(value: i + 1, child: Text('Tanggal ${i + 1}')),
              ),
              onChanged: (v) => setState(() => _day = v ?? 1),
            ),
            if (isEdit) ...[
              const SizedBox(height: 12),
              SwitchListTile(
                title: const Text('Aktifkan pengingat rutin',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                value: _isActive,
                activeThumbColor: AppTheme.emerald,
                onChanged: (v) => setState(() => _isActive = v),
                contentPadding: EdgeInsets.zero,
              ),
            ],
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _loading ? null : _save,
                icon: _loading
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(LucideIcons.check, size: 17),
                label: Text(isEdit ? 'Simpan Perubahan' : 'Simpan Tagihan Rutin'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
