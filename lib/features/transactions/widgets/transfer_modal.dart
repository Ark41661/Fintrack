import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';

Future<void> showTransferModal(BuildContext context, WidgetRef ref, {String? defaultFromId}) {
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
  String? _fromId, _toId;
  String _amountStr = '';
  final _noteCtrl = TextEditingController(text: 'Transfer Saldo Antar Rekening');

  double get _amount => double.tryParse(_amountStr.replaceAll(RegExp(r'[^0-9]'),'')) ?? 0;

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    return Container(
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(32)), border: Border(top: BorderSide(color: AppTheme.borderSlate))),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height*0.90),
      child: accountsAsync.when(
        data: (accounts){
          if(accounts.length<2){
            return Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.wallet_outlined, size: 40, color: AppTheme.textSlate500), const SizedBox(height: 8), const Text('Butuh minimal 2 rekening untuk transfer'), const SizedBox(height: 12), FilledButton(onPressed: ()=> Navigator.pop(context), child: const Text('Tutup'))]));
          }
          _fromId ??= widget.defaultFromId ?? accounts.first.id;
          _toId ??= accounts.firstWhere((a)=> a.id != _fromId, orElse: ()=> accounts.last).id;
          final fromAcc = accounts.firstWhere((a)=> a.id==_fromId);
          return Column(children:[
            Stack(children:[
              Align(child: Container(margin: const EdgeInsets.only(top: 10), width: 40, height: 4, decoration: BoxDecoration(color: AppTheme.borderSlate, borderRadius: BorderRadius.circular(20)))),
              Padding(padding: const EdgeInsets.fromLTRB(20,20,20,10), child: Row(children:[
                const Icon(Icons.swap_horiz, size: 16, color: AppTheme.royalBlue),
                const SizedBox(width: 8),
                const Expanded(child: Text('Transfer Antar Rekening', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
                InkWell(onTap: ()=> Navigator.pop(context), borderRadius: BorderRadius.circular(20), child: Container(width: 32, height: 32, decoration: BoxDecoration(color: AppTheme.bgSlate, shape: BoxShape.circle, border: Border.all(color: AppTheme.borderSlate)), child: const Icon(Icons.close, size: 16))),
              ])),
            ]),
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            Expanded(child: ListView(padding: EdgeInsets.only(left: 20, right: 20, top: 16, bottom: MediaQuery.of(context).viewInsets.bottom + 20), children:[
              const Center(child: Text('Nominal Transfer (Rp)', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500, fontWeight: FontWeight.w600))),
              const SizedBox(height: 6),
              TextField(
                autofocus: true,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 28, fontWeight: FontWeight.w900),
                decoration: const InputDecoration(hintText: '0', border: InputBorder.none, hintStyle: TextStyle(color: Color(0xFFCBD5E1))),
                controller: TextEditingController(text: _amount>0 ? formatRupiahNoSymbol(_amount) : _amountStr)..selection = TextSelection.collapsed(offset: (_amount>0 ? formatRupiahNoSymbol(_amount) : _amountStr).length),
                onChanged: (v)=> setState(()=> _amountStr=v.replaceAll(RegExp(r'[^0-9]'),'')),
              ),
              const SizedBox(height: 16),
              const Text('Dari Rekening Asal', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              FutureBuilder<double>(future: ref.read(balanceCalculatorProvider).calculateAccountBalance(_fromId!), builder: (c,s)=> DropdownButtonFormField<String>(
                value: _fromId,
                decoration: const InputDecoration(filled: true, fillColor: AppTheme.bgSlate),
                items: accounts.map((a)=> DropdownMenuItem(value: a.id, child: Text('${a.name} (Saldo: ${formatCurrency(s.data ?? 0)})', style: const TextStyle(fontSize: 12)))).toList(),
                onChanged: (v)=> setState((){ _fromId=v; if(_toId==v) _toId=accounts.firstWhere((a)=> a.id!=v).id; }),
              )),
              const SizedBox(height: 12),
              const Text('Ke Rekening Tujuan', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                value: _toId,
                decoration: const InputDecoration(filled: true, fillColor: AppTheme.bgSlate),
                items: accounts.where((a)=> a.id != _fromId).map((a)=> DropdownMenuItem(value: a.id, child: Text(a.name, style: const TextStyle(fontSize: 12)))).toList(),
                onChanged: (v)=> setState(()=> _toId=v),
              ),
              const SizedBox(height: 12),
              const Text('Catatan Transfer', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              TextField(controller: _noteCtrl, decoration: const InputDecoration(hintText: 'Contoh: Top Up E-Wallet, Pindah Kas...', hintStyle: TextStyle(fontSize: 12))),
              const SizedBox(height: 20),
              SizedBox(width: double.infinity, child: FilledButton.icon(
                onPressed: _amount<=0 ? null : () async {
                  if(_fromId==_toId){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Rekening asal dan tujuan tidak boleh sama.'))); return; }
                  final bal = await ref.read(balanceCalculatorProvider).calculateAccountBalance(_fromId!);
                  if(_amount > bal){ if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saldo ${fromAcc.name} tidak mencukupi (${formatCurrency(bal)}).'))); return; }
                  await ref.read(transactionServiceProvider).addTransfer(fromAccountId: _fromId!, toAccountId: _toId!, amount: _amount, date: DateTime.now(), note: _noteCtrl.text.trim());
                  invalidateFinancialData(ref);
                  if(mounted) Navigator.pop(context);
                  if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Transfer berhasil')));
                },
                icon: const Icon(Icons.check, size: 16),
                label: const Text('Kirim Transfer Sekarang', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                style: FilledButton.styleFrom(backgroundColor: AppTheme.royalBlue, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
              )),
            ])),
          ]);
        },
        loading: ()=> const SizedBox(height: 200, child: Center(child: CircularProgressIndicator())),
        error: (e,_)=> Padding(padding: const EdgeInsets.all(24), child: Text('Error $e')),
      ),
    );
  }
}
