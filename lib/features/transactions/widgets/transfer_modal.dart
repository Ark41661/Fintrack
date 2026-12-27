import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/app_alert.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  final _noteCtrl = TextEditingController(text: 'Transfer Saldo Antar Rekening');
  bool _loading = false;

  double _parseNum(String s) => evaluateAmountExpression(s);

  double get _amount => _parseNum(_amountCtrl.text);
  double get _fee => _parseNum(_feeCtrl.text);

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
    final border = AppTheme.borderColor(context);
    final secondary = AppTheme.secondaryText(context);

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border(top: BorderSide(color: border)),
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
                  Icon(Icons.wallet_outlined, size: 40, color: secondary),
                  const SizedBox(height: 8),
                  const Text('Butuh minimal 2 rekening aktif untuk transfer'),
                  const SizedBox(height: 12),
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
              Stack(
                children: [
                  Align(
                    child: Container(
                      margin: const EdgeInsets.only(top: 10),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: border,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
                    child: Row(
                      children: [
                        const Icon(Icons.swap_horiz, size: 18, color: AppTheme.royalBlue),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Transfer Antar Rekening',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close, size: 18),
                          tooltip: 'Tutup',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Divider(height: 1, color: border),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(
                    left: 20,
                    right: 20,
                    top: 16,
                    bottom: MediaQuery.of(context).viewInsets.bottom + 20,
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
                    const SizedBox(height: 6),
                    BigAmountField(controller: _amountCtrl),
                    const SizedBox(height: 16),
                    const Text(
                      'Dari Rekening Asal',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      key: ValueKey('transfer_from_$_fromId'),
                      initialValue: _fromId,
                      items: accounts.map((a) {
                        final bal = balancesMap[a.id] ?? a.initialBalance;
                        return DropdownMenuItem(
                          value: a.id,
                          child: Text(
                            '${a.name} (${formatCurrency(bal)})',
                            style: const TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (v) => setState(() {
                        _fromId = v;
                        if (_toId == v) {
                          _toId = accounts.firstWhere((a) => a.id != v).id;
                        }
                      }),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Ke Rekening Tujuan',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      key: ValueKey('transfer_to_${_fromId}_$_toId'),
                      initialValue: _toId,
                      items: destinations.map((a) {
                        final bal = balancesMap[a.id] ?? a.initialBalance;
                        return DropdownMenuItem(
                          value: a.id,
                          child: Text(
                            '${a.name} (${formatCurrency(bal)})',
                            style: const TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (v) => setState(() => _toId = v),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Biaya Admin (Opsional)',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _feeCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsFormatter()],
                      decoration: const InputDecoration(
                        prefixText: 'Rp ',
                        hintText: '0',
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Catatan Transfer',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _noteCtrl,
                      decoration: const InputDecoration(
                        hintText: 'Contoh: Top Up E-Wallet, Pindah Kas...',
                        hintStyle: TextStyle(fontSize: 12),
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
                                : const Icon(Icons.check, size: 16),
                            label: const Text(
                              'Kirim Transfer Sekarang',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.royalBlue,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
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
        title: 'Rekening Sama',
        message: 'Rekening asal dan tujuan tidak boleh sama.',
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
            'Sebagian dana di $fromAccName sedang terkunci untuk rencana. Saldo bebas rekening ini hanya ${formatCurrency(accountFreeCash.clamp(0, double.infinity))}. Tetap lanjut transfer?',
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
      invalidateFinancialData(ref);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transfer berhasil')),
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
