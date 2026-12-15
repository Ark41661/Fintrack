import 'package:drift/drift.dart' hide Column;
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  String _type = 'expense';
  String? _categoryId;
  String? _accountId;
  int _day = 1;
  bool _loading = false;
  bool _initDone = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadExisting() async {
    if (_initDone || widget.recurringId == null) return;
    _initDone = true;
    final r = await ref.read(databaseProvider).getRecurringById(widget.recurringId!);
    if (r == null || !mounted) return;
    setState(() {
      _nameCtrl.text = r.name;
      _amountCtrl.text = formatRupiahNoSymbol(r.amount);
      _type = r.type;
      _categoryId = r.categoryId;
      _accountId = r.accountId;
      _day = r.dayOfMonth;
    });
  }

  double _parseAmount(String v) => double.tryParse(v.replaceAll('.', '').replaceAll(',', '').replaceAll('Rp', '').trim()) ?? 0;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_accountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pilih rekening')));
      return;
    }
    final amount = _parseAmount(_amountCtrl.text);
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nominal harus > 0')));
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
          ));
        }
      }
      ref.invalidate(recurringProvider);
      if (mounted) context.pop();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.recurringId == null ? 'Tagihan rutin ditambahkan' : 'Tagihan rutin diperbarui')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.recurringId != null;
    // trigger load
    if (!_initDone && isEdit) {
      Future.microtask(_loadExisting);
    }
    final catsAsync = ref.watch(expenseCategoriesProvider);
    final accsAsync = ref.watch(accountsProvider);
    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      appBar: AppBar(
        backgroundColor: AppTheme.bgSlate,
        title: Text(isEdit ? 'Edit Tagihan Rutin' : 'Tambah Tagihan Rutin', style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFDBEAFE))),
              child: const Row(children: [Icon(Icons.info_outline, size: 16, color: AppTheme.royalBlue), SizedBox(width: 8), Expanded(child: Text('Tagihan akan diingatkan H-7, H-0, dan jika terlambat. Tap "Bayar Sekarang" di Beranda untuk lunas 1-tap.', style: TextStyle(fontSize: 11, color: AppTheme.royalBlue, height: 1.4)))]),
            ),
            const SizedBox(height: 16),
            TextFormField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Nama tagihan *', hintText: 'Contoh: Listrik PLN, Internet'), validator: (v) => v == null || v.trim().isEmpty ? 'Wajib diisi' : null),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amountCtrl,
              decoration: const InputDecoration(labelText: 'Nominal *', prefixText: 'Rp '),
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsFormatter()],
              validator: (v) => _parseAmount(v ?? '') <= 0 ? 'Nominal wajib > 0' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(value: _type, decoration: const InputDecoration(labelText: 'Jenis'), items: const [DropdownMenuItem(value: 'expense', child: Text('Pengeluaran')), DropdownMenuItem(value: 'income', child: Text('Pemasukan'))], onChanged: (v) => setState(() => _type = v ?? 'expense')),
            const SizedBox(height: 12),
            catsAsync.when(
              data: (cats) => DropdownButtonFormField<String>(
                value: _categoryId,
                decoration: const InputDecoration(labelText: 'Kategori (opsional)'),
                items: cats.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
                onChanged: (v) => setState(() => _categoryId = v),
              ),
              loading: () => const SizedBox(height: 50, child: Center(child: CircularProgressIndicator())),
              error: (e, _) => Text('Error $e'),
            ),
            const SizedBox(height: 12),
            accsAsync.when(
              data: (accs) {
                if (accs.isEmpty) {
                  return Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: AppTheme.amberBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFDE68A))), child: Row(children: [const Icon(Icons.warning_amber_rounded, size: 16, color: AppTheme.amber), const SizedBox(width: 8), const Expanded(child: Text('Belum ada rekening. Tambah rekening dulu di Dompet.', style: TextStyle(fontSize: 12, color: AppTheme.amberText))), TextButton(onPressed: () => context.push('/accounts/new'), child: const Text('Tambah'))]));
                }
                return DropdownButtonFormField<String>(
                  value: _accountId,
                  decoration: const InputDecoration(labelText: 'Rekening sumber *'),
                  items: accs.map((a) => DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
                  onChanged: (v) => setState(() => _accountId = v),
                  validator: (v) => v == null ? 'Pilih rekening' : null,
                );
              },
              loading: () => const CircularProgressIndicator(),
              error: (e, _) => Text('Error $e'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: _day,
              decoration: const InputDecoration(labelText: 'Tanggal jatuh tempo tiap bulan *'),
              items: List.generate(28, (i) => DropdownMenuItem(value: i + 1, child: Text('Tanggal ${i + 1}'))),
              onChanged: (v) => setState(() => _day = v ?? 1),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _loading ? null : _save, style: FilledButton.styleFrom(backgroundColor: AppTheme.royalBlue, padding: const EdgeInsets.symmetric(vertical: 14)), child: _loading ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text(isEdit ? 'Simpan Perubahan' : 'Tambah Tagihan')),
          ],
        ),
      ),
    );
  }
}
