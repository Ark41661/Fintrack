import 'package:drift/drift.dart' show Value;
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class PlanFormScreen extends ConsumerStatefulWidget {
  const PlanFormScreen({super.key, this.planId});

  final String? planId;

  @override
  ConsumerState<PlanFormScreen> createState() => _PlanFormScreenState();
}

class _PlanFormScreenState extends ConsumerState<PlanFormScreen> {
  final _nameController = TextEditingController();
  final _targetController = TextEditingController();
  final _noteController = TextEditingController();
  DateTime _deadline = DateTime.now().add(const Duration(days: 30));
  bool _loading = false;
  bool _isEdit = false;

  @override
  void initState(){
    super.initState();
    if(widget.planId!=null){ _isEdit=true; _load(); }
  }

  Future<void> _load() async {
    final p = await ref.read(databaseProvider).getPlanById(widget.planId!);
    if(p!=null && mounted){
      _nameController.text = p.name;
      _targetController.text = formatRupiahNoSymbol(p.targetAmount);
      _noteController.text = p.note;
      setState(()=> _deadline = p.deadline);
    }
  }

  double _parse(String s)=> double.tryParse(s.replaceAll(RegExp(r'[^0-9]'),'')) ?? 0;

  Future<void> _save() async {
    final target = _parse(_targetController.text);
    if (_nameController.text.trim().isEmpty){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nama rencana wajib diisi'))); return; }
    if (target <= 0){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Target harus > 0'))); return; }

    setState(() => _loading = true);
    try{
      if(_isEdit){
        final p = await ref.read(databaseProvider).getPlanById(widget.planId!);
        if(p!=null){
          await ref.read(databaseProvider).updatePlan(p.copyWith(name: _nameController.text.trim(), targetAmount: target, deadline: _deadline, note: _noteController.text.trim()));
          if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Rencana diperbarui - deadline bisa diubah kapan saja')));
        }
      } else {
        await ref.read(planServiceProvider).createPlan(
              name: _nameController.text.trim(),
              targetAmount: target,
              deadline: _deadline,
              note: _noteController.text.trim(),
            );
      }
      invalidateFinancialData(ref);
      if (mounted) context.pop();
    }catch(e){ if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e'))); }
    finally{ if(mounted) setState(()=> _loading=false); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      appBar: AppBar(backgroundColor: AppTheme.bgSlate, title: Text(_isEdit ? 'Edit Rencana Dana' : 'Buat Rencana Dana', style: const TextStyle(fontWeight: FontWeight.w700))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(labelText: 'Nama Rencana *', hintText: 'Contoh: Dana Darurat, Qurban 2026'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _targetController,
            decoration: const InputDecoration(
              labelText: 'Target Nominal *',
              prefixText: 'Rp ',
              hintText: '0',
            ),
            keyboardType: TextInputType.number,
            inputFormatters: [ThousandsFormatter()],
            style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          ListTile(
            title: const Text('Deadline'),
            subtitle: Text('${_deadline.day}/${_deadline.month}/${_deadline.year}'),
            trailing: const Icon(Icons.calendar_today),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _deadline,
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 3650)),
              );
              if (picked != null) setState(() => _deadline = picked);
            },
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _noteController,
            decoration: const InputDecoration(labelText: 'Catatan'),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _loading ? null : _save,
            child: _loading
                ? const CircularProgressIndicator()
                : const Text('Simpan'),
          ),
        ],
      ),
    );
  }
}
