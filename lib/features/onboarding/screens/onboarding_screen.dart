import 'package:drift/drift.dart' show Value;
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

/// Smart 3-Step Guided Onboarding ala Bank Jago Pocket Inspiration & Monzo.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  final _nameCtrl = TextEditingController();
  final _walletNameCtrl = TextEditingController(text: 'Rekening Utama');
  final _walletBalanceCtrl = TextEditingController();
  String _walletType = AccountTypes.bank;
  final Set<String> _selectedPresets = {'Dana Darurat'};
  bool _saving = false;

  static const _presets = [
    (name: 'Dana Darurat', target: 10000000.0, months: 12, icon: 'savings', color: 0xFF059669),
    (name: 'Pajak / Tahunan', target: 2500000.0, months: 6, icon: 'receipt_long', color: 0xFFD97706),
    (name: 'Liburan / Impian', target: 5000000.0, months: 9, icon: 'flight', color: 0xFF0284C7),
    (name: 'Upgrade Gadget', target: 8000000.0, months: 10, icon: 'laptop', color: 0xFF4F46E5),
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _walletNameCtrl.dispose();
    _walletBalanceCtrl.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    setState(() => _saving = true);
    try {
      final db = ref.read(databaseProvider);
      final name = _nameCtrl.text.trim();
      if (name.isNotEmpty) {
        await db.setSetting('profile_name', name);
      }

      final walletName = _walletNameCtrl.text.trim();
      final initialBal = evaluateAmountExpression(_walletBalanceCtrl.text);
      if (walletName.isNotEmpty) {
        final existingAccounts = await db.getAllAccounts();
        if (existingAccounts.isEmpty) {
          await db.insertAccount(AccountsCompanion.insert(
            id: const Uuid().v4(),
            name: walletName,
            type: _walletType,
            initialBalance: Value(initialBal),
            color: const Value(0xFF0F172A),
            createdAt: DateTime.now(),
          ));
        }
      }

      final planSvc = ref.read(planServiceProvider);
      for (final preset in _presets) {
        if (_selectedPresets.contains(preset.name)) {
          final id = await planSvc.createPlan(
            name: preset.name,
            targetAmount: preset.target,
            deadline: DateTime.now().add(Duration(days: preset.months * 30)),
            note: 'Dibuat dari Setup Awal FinTrack',
          );
          await planSvc.setPlanVisualMeta(
            id,
            icon: preset.icon,
            color: preset.color,
          );
        }
      }

      await db.setSetting('onboarding_done', 'true');
      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (mounted) context.go('/');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyelesaikan setup: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.secondaryText(context);

    return Scaffold(
      appBar: AppBar(
        title: Text('Setup Cepat (${_step + 1}/3)'),
        actions: [
          TextButton(
            onPressed: () async {
              await ref.read(databaseProvider).setSetting('onboarding_done', 'true');
              ref.invalidate(onboardingDoneProvider);
              if (context.mounted) context.go('/');
            },
            child: const Text('Lewati'),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: (_step + 1) / 3,
                  minHeight: 6,
                  backgroundColor: AppTheme.subtleFill(context),
                  valueColor: const AlwaysStoppedAnimation(AppTheme.emerald),
                ),
              ),
              const SizedBox(height: 24),
              Expanded(
                child: SingleChildScrollView(
                  child: switch (_step) {
                    0 => _buildStep1(secondary),
                    1 => _buildStep2(secondary),
                    _ => _buildStep3(secondary),
                  },
                ),
              ),
              Row(
                children: [
                  if (_step > 0) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving ? null : () => setState(() => _step--),
                        child: const Text('Kembali'),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _saving
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              if (_step < 2) {
                                setState(() => _step++);
                              } else {
                                _finish();
                              }
                            },
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(_step < 2 ? 'Lanjut' : 'Mulai Kelola Keuangan'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep1(Color secondary) {
    final themeMode = ref.watch(themeModeProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: AppTheme.obsidian,
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Icon(Icons.account_balance_wallet_rounded,
              color: AppTheme.emeraldBright, size: 28),
        ),
        const SizedBox(height: 18),
        const Text(
          'Selamat datang di FinTrack',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6),
        ),
        const SizedBox(height: 8),
        Text(
          'Pisahkan uang belanja harian dari dana rencana Anda — 100% lokal, pribadi, dan offline.',
          style: TextStyle(fontSize: 14, color: secondary, height: 1.5),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(
            labelText: 'Nama Panggilan Anda',
            hintText: 'Contoh: Daffa',
            prefixIcon: Icon(Icons.person_outline_rounded),
          ),
          textCapitalization: TextCapitalization.words,
        ),
        const SizedBox(height: 20),
        const Text('Pilih Tampilan', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        PillSegmentedBar<ThemeMode>(
          items: const [
            (value: ThemeMode.system, label: 'Sistem'),
            (value: ThemeMode.light, label: 'Terang'),
            (value: ThemeMode.dark, label: 'Gelap'),
          ],
          selected: themeMode,
          onSelect: (m) => ref.read(themeModeProvider.notifier).setThemeMode(m),
        ),
      ],
    );
  }

  Widget _buildStep2(Color secondary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Buat Dompet Pertama',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5),
        ),
        const SizedBox(height: 6),
        Text(
          'Masukkan rekening bank utama, e-wallet, atau kas tunai yang paling sering Anda pakai.',
          style: TextStyle(fontSize: 13, color: secondary, height: 1.5),
        ),
        const SizedBox(height: 20),
        PillSegmentedBar<String>(
          items: const [
            (value: AccountTypes.bank, label: 'Bank'),
            (value: AccountTypes.ewallet, label: 'E-Wallet'),
            (value: AccountTypes.cash, label: 'Tunai'),
          ],
          selected: _walletType,
          onSelect: (v) => setState(() => _walletType = v),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _walletNameCtrl,
          decoration: const InputDecoration(
            labelText: 'Nama Dompet / Rekening',
            hintText: 'Contoh: BCA Utama, Mandiri, GoPay',
          ),
        ),
        const SizedBox(height: 16),
        AmountInput(controller: _walletBalanceCtrl, label: 'Saldo Saat Ini'),
      ],
    );
  }

  Widget _buildStep3(Color secondary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Inspirasi Kantong Rencana',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5),
        ),
        const SizedBox(height: 6),
        Text(
          'Pilih kantong target yang ingin langsung dibuat. Anda bebas mengubah nominal & deadline kapan saja.',
          style: TextStyle(fontSize: 13, color: secondary, height: 1.5),
        ),
        const SizedBox(height: 18),
        for (final preset in _presets)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ObsidianCard(
              onTap: () {
                setState(() {
                  if (_selectedPresets.contains(preset.name)) {
                    _selectedPresets.remove(preset.name);
                  } else {
                    _selectedPresets.add(preset.name);
                  }
                });
              },
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Color(preset.color).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.savings_rounded,
                      color: Color(preset.color),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          preset.name,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Target awal Rp ${(preset.target / 1000000).toStringAsFixed(1).replaceAll('.0', '')} jt • ${preset.months} bulan',
                          style: TextStyle(fontSize: 12, color: secondary),
                        ),
                      ],
                    ),
                  ),
                  Checkbox(
                    value: _selectedPresets.contains(preset.name),
                    activeColor: AppTheme.emerald,
                    onChanged: (_) {
                      setState(() {
                        if (_selectedPresets.contains(preset.name)) {
                          _selectedPresets.remove(preset.name);
                        } else {
                          _selectedPresets.add(preset.name);
                        }
                      });
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
