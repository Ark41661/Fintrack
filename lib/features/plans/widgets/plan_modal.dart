import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/app_alert.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum PlanModalMode { create, deposit, withdraw }

Future<void> showPlanModal(
  BuildContext context,
  WidgetRef ref, {
  required PlanModalMode mode,
  PlanAllocation? plan,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PlanModal(mode: mode, plan: plan),
  );
}

class _PlanModal extends ConsumerStatefulWidget {
  const _PlanModal({required this.mode, this.plan});
  final PlanModalMode mode;
  final PlanAllocation? plan;

  @override
  ConsumerState<_PlanModal> createState() => _PlanModalState();
}

class _PlanModalState extends ConsumerState<_PlanModal> {
  final _nameCtrl = TextEditingController();
  final _targetCtrl = TextEditingController();
  final _depositCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _opCtrl = TextEditingController();

  String? _accId;
  DateTime _deadline = DateTime.now().add(const Duration(days: 90));
  String _selectedIcon = 'savings';
  int _selectedColor = kAccentColorPalette.first;
  bool _useEmojiTab = false;
  bool _lockOnCreate = false;
  bool _loading = false;

  static const _pocketIcons = [
    'savings',
    'home',
    'flight',
    'directions_car',
    'school',
    'laptop',
    'local_hospital',
    'favorite',
    'shopping_bag',
    'receipt_long',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final accs = ref.read(accountsProvider).valueOrNull ?? <Account>[];
      if (accs.isNotEmpty) {
        setState(() => _accId ??= accs.first.id);
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _targetCtrl.dispose();
    _depositCtrl.dispose();
    _noteCtrl.dispose();
    _opCtrl.dispose();
    super.dispose();
  }

  Future<bool> _verifyLockedWithdrawal(PlanAllocation plan) async {
    final isLocked = await ref.read(planServiceProvider).isPlanLocked(plan.id);
    if (!isLocked) return true;
    if (!mounted) return false;

    final sec = ref.read(securityServiceProvider);
    final pinEnabled = await sec.isPinSet();
    if (!mounted) return false;

    if (!pinEnabled) {
      return showConfirmAlert(
        context,
        title: 'Kantong Terkunci',
        message:
            '"${plan.name}" ditandai Terkunci agar tidak terpakai impulsif. Yakin tetap ingin menarik dana?',
        confirmText: 'Ya, Tarik',
        confirmColor: AppTheme.amber,
      );
    }

    final pinCtrl = TextEditingController();
    String? err;
    try {
      final verified = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: const Text('Buka Kunci Kantong'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Masukkan 4 digit PIN untuk menarik dana dari kantong terkunci "${plan.name}".',
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pinCtrl,
                  obscureText: true,
                  maxLength: 4,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(
                    labelText: 'PIN 4 Digit',
                    counterText: '',
                  ),
                ),
                if (err != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(err!, style: const TextStyle(color: AppTheme.rose, fontSize: 12)),
                  ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
              FilledButton(
                onPressed: () async {
                  final ok = await sec.verifyPin(pinCtrl.text.trim());
                  if (ok && ctx.mounted) {
                    Navigator.pop(ctx, true);
                  } else {
                    setDialogState(() => err = 'PIN salah');
                  }
                },
                child: const Text('Verifikasi'),
              ),
            ],
          ),
        ),
      );
      return verified == true;
    } finally {
      pinCtrl.dispose();
    }
  }

  Future<void> _submit() async {
    final db = ref.read(databaseProvider);
    final accs = await db.getActiveAccounts();
    if (!mounted) return;

    if (widget.mode == PlanModalMode.create) {
      final name = _nameCtrl.text.trim();
      final target = evaluateAmountExpression(_targetCtrl.text);
      final dep = evaluateAmountExpression(_depositCtrl.text);
      if (name.isEmpty) {
        await showErrorAlert(context, title: 'Nama Wajib', message: 'Mohon masukkan nama kantong rencana.');
        return;
      }
      if (target <= 0) {
        await showErrorAlert(context, title: 'Target Wajib', message: 'Target nominal harus lebih dari 0.');
        return;
      }
      if (dep > 0 && accs.isEmpty) {
        await showErrorAlert(context, title: 'Belum Ada Dompet', message: 'Buat dompet terlebih dahulu untuk setoran awal.');
        return;
      }

      setState(() => _loading = true);
      try {
        final planSvc = ref.read(planServiceProvider);
        final id = await planSvc.createPlan(
          name: name,
          targetAmount: target,
          deadline: _deadline,
          note: _noteCtrl.text.trim(),
          initialDeposit: dep,
          accountId: dep > 0 ? (_accId ?? accs.first.id) : null,
        );
        await planSvc.setPlanVisualMeta(
          id,
          icon: _selectedIcon,
          color: _selectedColor,
        );
        if (_lockOnCreate) {
          await planSvc.setPlanLocked(id, true);
        }
        HapticFeedback.mediumImpact();
        invalidateFinancialData(ref);
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Kantong "$name" dibuat')),
          );
        }
      } catch (e) {
        if (mounted) {
          await showErrorAlert(
            context,
            title: 'Gagal Membuat Kantong',
            message: e.toString().replaceFirst('Exception: ', ''),
          );
        }
      } finally {
        if (mounted) setState(() => _loading = false);
      }
      return;
    }

    final plan = widget.plan!;
    final amt = evaluateAmountExpression(_opCtrl.text);
    if (amt <= 0) {
      await showErrorAlert(
        context,
        title: 'Nominal Wajib',
        message: widget.mode == PlanModalMode.deposit
            ? 'Masukkan nominal setoran lebih dari 0.'
            : 'Masukkan nominal penarikan lebih dari 0.',
      );
      return;
    }

    if (widget.mode == PlanModalMode.deposit) {
      if (accs.isEmpty) {
        await showErrorAlert(context, title: 'Belum Ada Dompet', message: 'Buat dompet terlebih dahulu.');
        return;
      }
      final accId = _accId ?? accs.first.id;
      setState(() => _loading = true);
      try {
        await ref.read(planServiceProvider).allocateToPlan(
              planId: plan.id,
              accountId: accId,
              amount: amt,
            );
        HapticFeedback.mediumImpact();
        invalidateFinancialData(ref);
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Setoran dana rencana berhasil')),
          );
        }
      } catch (e) {
        if (mounted) {
          await showErrorAlert(
            context,
            title: 'Setoran Gagal',
            message: e.toString().replaceFirst('Exception: ', ''),
          );
        }
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    } else {
      final allowed = await _verifyLockedWithdrawal(plan);
      if (!allowed || !mounted) return;
      setState(() => _loading = true);
      try {
        await ref.read(planServiceProvider).deallocateFromPlan(
              planId: plan.id,
              amount: amt,
              preferredAccountId: _accId,
            );
        HapticFeedback.lightImpact();
        invalidateFinancialData(ref);
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Dana dikembalikan ke Saldo Bebas')),
          );
        }
      } catch (e) {
        if (mounted) {
          await showErrorAlert(
            context,
            title: 'Penarikan Gagal',
            message: e.toString().replaceFirst('Exception: ', ''),
          );
        }
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final balancesMap = ref.watch(accountBalancesProvider).valueOrNull ?? {};
    final lockedMap = ref.watch(accountLockedAmountsProvider).valueOrNull ?? {};
    final isCreate = widget.mode == PlanModalMode.create;
    final isDeposit = widget.mode == PlanModalMode.deposit;
    final title = isCreate
        ? 'Buat Kantong Rencana Baru'
        : isDeposit
            ? 'Setor: ${widget.plan?.name}'
            : 'Tarik: ${widget.plan?.name}';

    final surface = AppTheme.surfaceCard(context);
    final subtle = AppTheme.subtleFill(context);
    final secondary = AppTheme.secondaryText(context);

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
                color: secondary.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
            child: Row(
              children: [
                CategoryIconView(
                  iconName: _selectedIcon,
                  color: Color(_selectedColor),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(LucideIcons.x, size: 20),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: accountsAsync.when(
              data: (accs) {
                if (accs.isEmpty && isDeposit) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('Buat dompet terlebih dahulu')),
                  );
                }
                if (accs.isNotEmpty && (_accId == null || !accs.any((a) => a.id == _accId))) {
                  _accId = accs.first.id;
                }

                return ListView(
                  padding: EdgeInsets.only(
                    left: 20,
                    right: 20,
                    top: 16,
                    bottom: MediaQuery.of(context).viewInsets.bottom + 24,
                  ),
                  children: [
                    if (isCreate) ...[
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nama Kantong / Target *',
                          hintText: 'Contoh: Dana Darurat, Pajak Motor, Liburan...',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _targetCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [ThousandsFormatter()],
                        style: AppTheme.moneyStyle(context, fontSize: 15, fontWeight: FontWeight.w800),
                        decoration: const InputDecoration(
                          labelText: 'Target Nominal *',
                          prefixText: 'Rp ',
                          hintText: '0',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _depositCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [ThousandsFormatter()],
                        style: AppTheme.moneyStyle(context, fontSize: 14),
                        decoration: const InputDecoration(
                          labelText: 'Setoran Awal (Opsional)',
                          prefixText: 'Rp ',
                          hintText: '0',
                        ),
                      ),
                      if (accs.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          key: ValueKey('plan_create_acc_$_accId'),
                          initialValue: _accId,
                          decoration: const InputDecoration(labelText: 'Dompet Sumber Setoran'),
                          items: accs.map((a) {
                            final bal = balancesMap[a.id] ?? a.initialBalance;
                            final free = (bal - (lockedMap[a.id] ?? 0))
                                .clamp(0.0, double.infinity)
                                .toDouble();
                            return DropdownMenuItem(
                              value: a.id,
                              child: Text(
                                '${a.name} (Bebas: ${formatRupiah(free)})',
                                style: const TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (v) => setState(() => _accId = v),
                        ),
                      ],
                      const SizedBox(height: 14),
                      const Text('Warna & Ikon Kantong',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: kAccentColorPalette.map((c) {
                            final sel = c == _selectedColor;
                            return GestureDetector(
                              onTap: () => setState(() => _selectedColor = c),
                              child: Container(
                                margin: const EdgeInsets.only(right: 8),
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: Color(c),
                                  shape: BoxShape.circle,
                                  border: sel ? Border.all(color: Colors.white, width: 2) : null,
                                ),
                                child: sel
                                    ? const Icon(LucideIcons.check, size: 14, color: Colors.white)
                                    : null,
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          ChoiceChip(
                            label: const Text('Ikon Minimalis', style: TextStyle(fontSize: 11)),
                            selected: !_useEmojiTab,
                            onSelected: (_) => setState(() => _useEmojiTab = false),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('Emoji 😊', style: TextStyle(fontSize: 11)),
                            selected: _useEmojiTab,
                            onSelected: (_) => setState(() => _useEmojiTab = true),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (!_useEmojiTab)
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _pocketIcons.map((ic) {
                            final sel = ic == _selectedIcon;
                            return InkWell(
                              onTap: () => setState(() => _selectedIcon = ic),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: sel ? Color(_selectedColor) : subtle,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  iconFromName(ic),
                                  size: 19,
                                  color: sel ? Colors.white : secondary,
                                ),
                              ),
                            );
                          }).toList(),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: kCategoryEmojis.map((em) {
                            final code = encodeEmojiIcon(em);
                            final sel = code == _selectedIcon;
                            return InkWell(
                              onTap: () => setState(() => _selectedIcon = code),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: 40,
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: sel
                                      ? Color(_selectedColor).withValues(alpha: 0.22)
                                      : subtle,
                                  borderRadius: BorderRadius.circular(12),
                                  border: sel
                                      ? Border.all(color: Color(_selectedColor), width: 1.5)
                                      : null,
                                ),
                                child: Text(em, style: const TextStyle(fontSize: 20)),
                              ),
                            );
                          }).toList(),
                        ),
                      const SizedBox(height: 14),
                      InkWell(
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _deadline,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 365 * 10)),
                          );
                          if (d != null) setState(() => _deadline = d);
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                          decoration: BoxDecoration(
                            color: subtle,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              const Icon(LucideIcons.calendar, size: 16),
                              const SizedBox(width: 10),
                              Text(
                                'Target: ${_deadline.day}/${_deadline.month}/${_deadline.year}',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                              const Spacer(),
                              Text('Ubah', style: TextStyle(fontSize: 12, color: secondary)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile(
                        title: const Text('Kunci Kantong (Anti Impulsif)',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: const Text('Minta verifikasi ekstra saat penarikan',
                            style: TextStyle(fontSize: 11)),
                        value: _lockOnCreate,
                        activeThumbColor: AppTheme.amber,
                        contentPadding: EdgeInsets.zero,
                        onChanged: (v) => setState(() => _lockOnCreate = v),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _noteCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Catatan (Opsional)',
                          hintText: 'Contoh: Target 6x pengeluaran bulanan',
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 8),
                      Text(
                        isDeposit
                            ? 'Nominal Setoran (Rp)'
                            : 'Nominal Tarik ke Saldo Bebas (Tersedia: ${formatCurrency(widget.plan?.currentAmount ?? 0)})',
                        style: TextStyle(fontSize: 12, color: secondary, fontWeight: FontWeight.w600),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      BigAmountField(controller: _opCtrl),
                      if (accs.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        DropdownButtonFormField<String>(
                          key: ValueKey('plan_op_acc_$_accId'),
                          initialValue: _accId,
                          decoration: InputDecoration(
                            labelText: isDeposit
                                ? 'Ambil Dari Dompet (Saldo Bebas)'
                                : 'Prioritas Lepas Kunci Dompet',
                          ),
                          items: accs.map((a) {
                            final bal = balancesMap[a.id] ?? a.initialBalance;
                            final free = (bal - (lockedMap[a.id] ?? 0))
                                .clamp(0.0, double.infinity)
                                .toDouble();
                            return DropdownMenuItem(
                              value: a.id,
                              child: Text(
                                isDeposit ? '${a.name} (Bebas: ${formatRupiah(free)})' : a.name,
                                style: const TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (v) => setState(() => _accId = v),
                        ),
                      ],
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _loading ? null : _submit,
                        icon: _loading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(LucideIcons.check, size: 18),
                        label: Text(
                          isCreate
                              ? 'Buat Kantong Rencana'
                              : isDeposit
                                  ? 'Konfirmasi Setor'
                                  : 'Konfirmasi Tarik',
                        ),
                      ),
                    ),
                  ],
                );
              },
              loading: () => const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Padding(padding: const EdgeInsets.all(16), child: Text('Error: $e')),
            ),
          ),
        ],
      ),
    );
  }
}
