import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/app_alert.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Future<void> showTransferModal(
  BuildContext context,
  WidgetRef ref, {
  String? defaultFromId,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TransferModal(defaultFromId: defaultFromId),
  );
}

class _TransferModal extends ConsumerStatefulWidget {
  const _TransferModal({this.defaultFromId});
  final String? defaultFromId;

  @override
  ConsumerState<_TransferModal> createState() => _TransferModalState();
}

class _TransferModalState extends ConsumerState<_TransferModal> {
  String? _fromId;
  String? _toId;
  final _amountCtrl = TextEditingController();
  final _feeCtrl = TextEditingController();
  final _noteCtrl = TextEditingController(text: 'Transfer Antar Dompet');
  bool _loading = false;

  double get _amount => evaluateAmountExpression(_amountCtrl.text);
  double get _fee => evaluateAmountExpression(_feeCtrl.text);

  @override
  void dispose() {
    _amountCtrl.dispose();
    _feeCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final balancesMap = ref.watch(accountBalancesProvider).valueOrNull ?? {};
    final surface = AppTheme.surfaceCard(context);
    final subtle = AppTheme.subtleFill(context);
    final secondary = AppTheme.secondaryText(context);

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.90),
      child: accountsAsync.when(
        data: (accounts) {
          if (accounts.length < 2) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.wallet, size: 36, color: secondary),
                  const SizedBox(height: 10),
                  const Text(
                    'Butuh minimal 2 dompet aktif untuk transfer',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Tutup'),
                  ),
                ],
              ),
            );
          }

          _fromId ??= widget.defaultFromId ?? accounts.first.id;
          if (!accounts.any((a) => a.id == _fromId)) {
            _fromId = accounts.first.id;
          }
          final destinations = accounts.where((a) => a.id != _fromId).toList();
          if (_toId == null || !destinations.any((a) => a.id == _toId)) {
            _toId = destinations.first.id;
          }
          final fromAcc = accounts.firstWhere((a) => a.id == _fromId);

          return Column(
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
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppTheme.sky.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(LucideIcons.arrowLeftRight,
                          size: 17, color: AppTheme.sky),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Transfer Antar Dompet',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(LucideIcons.x, size: 19),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(
                    left: 20,
                    right: 20,
                    top: 14,
                    bottom: MediaQuery.of(context).viewInsets.bottom + 24,
                  ),
                  children: [
                    Center(
                      child: Text(
                        'Nominal Transfer (Rp)',
                        style: TextStyle(
                          fontSize: 11,
                          color: secondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    BigAmountField(controller: _amountCtrl),
                    const SizedBox(height: 14),
                    const Text('Dari Dompet Asal',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 60,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: accounts.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final a = accounts[idx];
                          final sel = a.id == _fromId;
                          final col = Color(a.color);
                          final bal = balancesMap[a.id] ?? a.initialBalance;
                          return InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _fromId = a.id;
                                if (_toId == a.id) {
                                  _toId = accounts.firstWhere((x) => x.id != a.id).id;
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
                                  Text(
                                    formatCompactCurrency(bal),
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: sel
                                          ? Colors.white.withValues(alpha: 0.85)
                                          : secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text('Ke Dompet Tujuan',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 60,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: destinations.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final a = destinations[idx];
                          final sel = a.id == _toId;
                          final col = Color(a.color);
                          final bal = balancesMap[a.id] ?? a.initialBalance;
                          return InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _toId = a.id);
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
                                  Text(
                                    formatCompactCurrency(bal),
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: sel
                                          ? Colors.white.withValues(alpha: 0.85)
                                          : secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _feeCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsFormatter()],
                      decoration: const InputDecoration(
                        labelText: 'Biaya Admin (Opsional)',
                        prefixText: 'Rp ',
                        hintText: '0',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _noteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Catatan Transfer',
                        hintText: 'Contoh: Top Up E-Wallet, Pindah Kas...',
                      ),
                    ),
                    const SizedBox(height: 20),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _amountCtrl,
                      builder: (context, _, _) {
                        return SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: (_loading || _amount <= 0)
                                ? null
                                : () => _submit(fromAcc.name),
                            icon: _loading
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(LucideIcons.check, size: 17),
                            label: const Text('Kirim Transfer Sekarang'),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          );
        },
        loading: () => const SizedBox(
          height: 200,
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, _) => Padding(padding: const EdgeInsets.all(24), child: Text('Error: $e')),
      ),
    );
  }

  Future<void> _submit(String fromAccName) async {
    if (_fromId == _toId) {
      await showErrorAlert(
        context,
        title: 'Dompet Sama',
        message: 'Dompet asal dan tujuan tidak boleh sama.',
      );
      return;
    }

    final totalDeduction = _amount + _fee;
    final calc = ref.read(balanceCalculatorProvider);
    final bal = await calc.calculateAccountBalance(_fromId!);
    if (totalDeduction > bal + 0.001) {
      if (mounted) {
        await showErrorAlert(
          context,
          title: 'Saldo Tidak Mencukupi',
          message:
              'Saldo $fromAccName (${formatCurrency(bal)}) tidak mencukupi untuk transfer ${formatCurrency(totalDeduction)}.',
        );
      }
      return;
    }

    final accountFreeCash = await calc.calculateAccountFreeCash(_fromId!);
    if (totalDeduction > accountFreeCash + 0.001 && mounted) {
      final proceed = await showConfirmAlert(
        context,
        title: 'Mengambil Dana Terencana',
        message:
            'Sebagian dana di $fromAccName sedang terkunci untuk rencana. Saldo bebas dompet ini hanya ${formatCurrency(accountFreeCash.clamp(0, double.infinity))}. Tetap lanjut transfer?',
        confirmText: 'Tetap Transfer',
        confirmColor: AppTheme.amber,
      );
      if (!proceed) return;
    }

    setState(() => _loading = true);
    try {
      await ref.read(transactionServiceProvider).addTransfer(
            fromAccountId: _fromId!,
            toAccountId: _toId!,
            amount: _amount,
            feeAmount: _fee,
            date: DateTime.now(),
            note: _noteCtrl.text.trim(),
          );
      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Transfer berhasil'),
            backgroundColor: AppTheme.emerald,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        await showErrorAlert(
          context,
          title: 'Transfer Gagal',
          message: e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}
