import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
  void initState() {
    super.initState();
    if (widget.planId != null) {
      _isEdit = true;
      _load();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await ref.read(databaseProvider).getPlanById(widget.planId!);
    if (p != null && mounted) {
      _nameController.text = p.name;
      _targetController.text = formatRupiahNoSymbol(p.targetAmount);
      _noteController.text = p.note;
      setState(() => _deadline = p.deadline);
    }
  }

  Future<void> _save() async {
    final target = evaluateAmountExpression(_targetController.text);
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama kantong rencana wajib diisi')),
      );
      return;
    }
    if (target <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Target harus lebih dari Rp 0')),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      final service = ref.read(planServiceProvider);
      if (_isEdit) {
        await service.updatePlanDetails(
          planId: widget.planId!,
          name: _nameController.text.trim(),
          targetAmount: target,
          deadline: _deadline,
          note: _noteController.text.trim(),
        );
      } else {
        await service.createPlan(
          name: _nameController.text.trim(),
          targetAmount: target,
          deadline: _deadline,
          note: _noteController.text.trim(),
        );
      }
      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEdit ? 'Kantong rencana diperbarui' : 'Kantong rencana dibuat'),
            backgroundColor: AppTheme.emerald,
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal: ${e.toString().replaceFirst('Exception: ', '')}')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final firstDate = _deadline.isBefore(today) ? _deadline : today;
    final secondary = AppTheme.secondaryText(context);

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Kantong Rencana' : 'Buat Kantong Rencana'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          ObsidianCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nama Kantong / Target *',
                    hintText: 'Contoh: Dana Darurat, Liburan, Qurban 2027',
                    prefixIcon: Icon(LucideIcons.piggyBank, size: 17),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Target Nominal (Rp)',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: secondary),
                ),
                const SizedBox(height: 4),
                BigAmountField(controller: _targetController),
              ],
            ),
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _deadline,
                firstDate: firstDate,
                lastDate: DateTime.now().add(const Duration(days: 3650)),
              );
              if (picked != null) setState(() => _deadline = picked);
            },
            borderRadius: BorderRadius.circular(18),
            child: ObsidianCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              child: Row(
                children: [
                  const Icon(LucideIcons.calendar, size: 18, color: AppTheme.emerald),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Target Tanggal (Deadline)',
                            style: TextStyle(fontSize: 11, color: secondary)),
                        const SizedBox(height: 2),
                        Text(
                          date_util.formatDate(_deadline),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  Text('Ubah', style: TextStyle(fontSize: 12, color: secondary)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _noteController,
            decoration: const InputDecoration(
              labelText: 'Catatan (Opsional)',
              prefixIcon: Icon(LucideIcons.fileText, size: 17),
            ),
            maxLines: 2,
          ),
          const SizedBox(height: 24),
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
              label: Text(_isEdit ? 'Simpan Perubahan' : 'Buat Kantong Rencana'),
            ),
          ),
        ],
      ),
    );
  }
}
