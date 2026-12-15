import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:drift/drift.dart' show Value;
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';

Future<void> showAccountModal(BuildContext context, WidgetRef ref, {String? accountId}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AccountModal(accountId: accountId),
  );
}

class _AccountModal extends ConsumerStatefulWidget {
  const _AccountModal({this.accountId});
  final String? accountId;
  @override
  ConsumerState<_AccountModal> createState() => _AccountModalState();
}

class _AccountModalState extends ConsumerState<_AccountModal> {
  final _nameCtrl = TextEditingController();
  final _numberCtrl = TextEditingController();
  String _type = AccountTypes.bank;
  String _color = '#2563EB';
  String _balanceStr = '';
  bool _loading = false;
  DateTime? _origCreated;

  final _colors = ['#2563EB','#1D4ED8','#0284C7','#0EA5E9','#10B981','#059669','#6366F1','#8B5CF6'];

  int get _colorInt => int.parse(_color.replaceFirst('#','0xFF'));
  double get _balance => double.tryParse(_balanceStr.replaceAll(RegExp(r'[^0-9]'),'')) ?? 0;

  @override
  void initState(){ super.initState(); if(widget.accountId!=null) _load(); }

  Future<void> _load() async {
    final acc = await ref.read(databaseProvider).getAccountById(widget.accountId!);
    if(acc!=null && mounted){
      _nameCtrl.text = acc.name;
      _numberCtrl.text = acc.accountNumber ?? '';
      _balanceStr = acc.initialBalance.toStringAsFixed(0);
      setState((){ _type = acc.type; _color = '#${acc.color.toRadixString(16).padLeft(8,'0').substring(2).toUpperCase()}'; _origCreated = acc.createdAt; });
    }
  }

  Future<void> _save() async {
    if(_nameCtrl.text.trim().isEmpty){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Mohon masukkan nama rekening / dompet.'))); return; }
    setState(()=> _loading=true);
    try{
      final db = ref.read(databaseProvider);
      final id = widget.accountId ?? const Uuid().v4();
      final comp = AccountsCompanion(
        id: Value(id),
        name: Value(_nameCtrl.text.trim()),
        type: Value(_type),
        initialBalance: Value(_balance),
        color: Value(_colorInt),
        accountNumber: Value(_numberCtrl.text.trim().isEmpty? null : _numberCtrl.text.trim()),
        isActive: const Value(true),
        createdAt: Value(_origCreated ?? DateTime.now()),
      );
      if(widget.accountId!=null) await db.updateAccount(comp); else await db.insertAccount(comp);
      invalidateFinancialData(ref);
      if(mounted) Navigator.pop(context);
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.accountId!=null? 'Rekening diperbarui':'Rekening "${_nameCtrl.text.trim()}" disimpan')));
    }catch(e){ if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e')));}
    finally{ if(mounted) setState(()=> _loading=false); }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(32)), border: Border(top: BorderSide(color: AppTheme.borderSlate))),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height*0.90),
      child: Column(children: [
        // drag handle + header
        Stack(children:[
          Align(alignment: Alignment.topCenter, child: Container(margin: const EdgeInsets.only(top: 10), width: 40, height: 4, decoration: BoxDecoration(color: AppTheme.borderSlate, borderRadius: BorderRadius.circular(20)))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
            child: Row(children:[
              const Icon(Icons.account_balance, size: 16, color: AppTheme.royalBlue),
              const SizedBox(width: 8),
              const Expanded(child: Text('Tambah Rekening / Dompet Baru', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
              InkWell(onTap: ()=> Navigator.pop(context), borderRadius: BorderRadius.circular(20), child: Container(width: 32, height: 32, decoration: BoxDecoration(color: AppTheme.bgSlate, shape: BoxShape.circle, border: Border.all(color: AppTheme.borderSlate)), child: const Icon(Icons.close, size: 16, color: AppTheme.textSlate500))),
            ]),
          ),
        ]),
        const Divider(height: 1, color: Color(0xFFF1F5F9)),
        Expanded(child: ListView(padding: EdgeInsets.only(left: 20, right: 20, top: 16, bottom: MediaQuery.of(context).viewInsets.bottom + 20), children: [
          const Text('Tipe Rekening', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textSlate900)),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 4, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 1.0,
            children: [
              _TypeBtn(id: AccountTypes.bank, label: 'Bank', icon: Icons.account_balance, selected: _type==AccountTypes.bank, onTap: ()=> setState(()=> _type=AccountTypes.bank)),
              _TypeBtn(id: AccountTypes.ewallet, label: 'E-Wallet', icon: Icons.smartphone, selected: _type==AccountTypes.ewallet, onTap: ()=> setState(()=> _type=AccountTypes.ewallet)),
              _TypeBtn(id: AccountTypes.cash, label: 'Tunai', icon: Icons.wallet_outlined, selected: _type==AccountTypes.cash, onTap: ()=> setState(()=> _type=AccountTypes.cash)),
              _TypeBtn(id: AccountTypes.investment, label: 'Investasi', icon: Icons.trending_up, selected: _type==AccountTypes.investment, onTap: ()=> setState(()=> _type=AccountTypes.investment)),
            ],
          ),
          const SizedBox(height: 16),
          const Text('Nama Rekening / Akun', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          TextField(controller: _nameCtrl, decoration: const InputDecoration(hintText: 'Contoh: BCA Payroll, GoPay Utama, Dompet Saku...', hintStyle: TextStyle(fontSize: 12)), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          const Text('Nomor Rekening / No HP (Opsional)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          TextField(controller: _numberCtrl, decoration: const InputDecoration(hintText: 'Contoh: 8820 491 201 atau 0812-xxxx', hintStyle: TextStyle(fontSize: 12)), style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 12),
          const Text('Saldo Awal (Rp)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          TextField(
            controller: TextEditingController(text: _balance>0 ? formatRupiahNoSymbol(_balance) : _balanceStr)..selection = TextSelection.collapsed(offset: (_balance>0 ? formatRupiahNoSymbol(_balance) : _balanceStr).length),
            onChanged: (v)=> setState(()=> _balanceStr=v.replaceAll(RegExp(r'[^0-9]'),'')),
            keyboardType: TextInputType.number,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 16, fontWeight: FontWeight.w800),
            decoration: const InputDecoration(hintText: '0', prefixText: 'Rp '),
          ),
          const SizedBox(height: 12),
          const Text('Warna Kartu', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: _colors.map((c){
            final sel = c==_color;
            return GestureDetector(
              onTap: ()=> setState(()=> _color=c),
              child: Container(margin: const EdgeInsets.only(right: 10), width: 28, height: 28, decoration: BoxDecoration(color: Color(int.parse(c.replaceFirst('#','0xFF'))), shape: BoxShape.circle, border: sel ? Border.all(color: AppTheme.royalBlue, width: 2) : null, boxShadow: sel ? [BoxShadow(color: AppTheme.royalBlue.withValues(alpha: 0.3), blurRadius: 6)] : null), child: sel ? const Icon(Icons.check, size: 14, color: Colors.white) : null),
            );
          }).toList())),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _loading? null : _save,
              icon: _loading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check, size: 16),
              label: Text(widget.accountId!=null ? 'Update Rekening' : 'Simpan Rekening', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              style: FilledButton.styleFrom(backgroundColor: AppTheme.royalBlue, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            ),
          ),
        ])),
      ]),
    );
  }
}

class _TypeBtn extends StatelessWidget {
  const _TypeBtn({required this.id, required this.label, required this.icon, required this.selected, required this.onTap});
  final String id; final String label; final IconData icon; final bool selected; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(color: selected? AppTheme.royalBlue : AppTheme.bgSlate, borderRadius: BorderRadius.circular(16), border: Border.all(color: selected? AppTheme.royalBlue : AppTheme.borderSlate)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 18, color: selected? Colors.white: AppTheme.textSlate600),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: selected? Colors.white: AppTheme.textSlate600)),
        ]),
      ),
    );
  }
}
