import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show Value;
import 'package:uuid/uuid.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';

enum PlanModalMode { create, deposit, withdraw }

Future<void> showPlanModal(BuildContext context, WidgetRef ref, {required PlanModalMode mode, PlanAllocation? plan}) {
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
  // create
  final _nameCtrl = TextEditingController();
  final _targetCtrl = TextEditingController();
  final _depositCtrl = TextEditingController();
  String? _accId;
  String _category = 'Tabungan Target';
  String _deadline = DateTime.now().add(const Duration(days: 90)).toIso8601String().substring(0,10);
  final _noteCtrl = TextEditingController();
  // operation
  final _opCtrl = TextEditingController();

  double _parse(String s) => double.tryParse(s.replaceAll(RegExp(r'[^0-9]'),'')) ?? 0;

  @override
  void initState(){
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_){
      final accs = ref.read(accountsProvider).maybeWhen(data: (l)=> l, orElse: ()=> <Account>[]);
      if(accs!=null && accs.isNotEmpty) setState(()=> _accId = _accId ?? accs.first.id);
    });
  }

  Future<void> _submit() async {
    final db = ref.read(databaseProvider);
    final accs = await db.getActiveAccounts();
    if(accs.isEmpty){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Buat rekening dulu'))); return; }
    _accId ??= accs.first.id;
    final acc = accs.firstWhere((a)=> a.id==_accId, orElse: ()=> accs.first);
    final bal = await ref.read(balanceCalculatorProvider).calculateAccountBalance(acc.id);

    if(widget.mode==PlanModalMode.create){
      final name = _nameCtrl.text.trim();
      final target = _parse(_targetCtrl.text);
      final dep = _parse(_depositCtrl.text);
      if(name.isEmpty){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Mohon masukkan nama rencana alokasi.'))); return; }
      if(target<=0){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Mohon masukkan target nominal dana.'))); return; }
      if(dep>0 && dep>bal){ ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saldo di ${acc.name} tidak mencukupi untuk setoran awal.'))); return; }
      // create plan
      final id = const Uuid().v4();
      await db.insertPlan(PlanAllocationsCompanion.insert(id: id, name: name, targetAmount: target, deadline: DateTime.parse(_deadline), note: Value(_noteCtrl.text.trim()), status: Value(dep>=target? 'funded':'active'), createdAt: DateTime.now(), currentAmount: Value(dep)));
      if(dep>0){
        await db.insertPlanSource(PlanAllocationSourcesCompanion.insert(id: const Uuid().v4(), planId: id, accountId: acc.id, amount: dep, allocatedAt: DateTime.now()));
      }
      invalidateFinancialData(ref);
      if(mounted) Navigator.pop(context);
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Rencana "$name" disimpan')));
    } else if(widget.mode==PlanModalMode.deposit){
      final amt = _parse(_opCtrl.text);
      final plan = widget.plan!;
      if(amt<=0){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Masukkan nominal setoran.'))); return; }
      if(amt>bal){ ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saldo ${acc.name} tidak mencukupi (${formatCurrency(bal)}).'))); return; }
      await ref.read(planServiceProvider).allocateToPlan(planId: plan.id, accountId: acc.id, amount: amt);
      invalidateFinancialData(ref);
      if(mounted) Navigator.pop(context);
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Setoran berhasil')));
    } else {
      final amt = _parse(_opCtrl.text);
      final plan = widget.plan!;
      if(amt<=0){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Masukkan nominal pencairan.'))); return; }
      if(amt>plan.currentAmount){ ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Dana di rencana ${plan.name} hanya tersisa ${formatCurrency(plan.currentAmount)}.'))); return; }
      await ref.read(planServiceProvider).deallocateFromPlan(planId: plan.id, amount: amt);
      invalidateFinancialData(ref);
      if(mounted) Navigator.pop(context);
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pencairan berhasil')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final isCreate = widget.mode==PlanModalMode.create;
    final isDeposit = widget.mode==PlanModalMode.deposit;
    final title = isCreate ? 'Buat Rencana Alokasi Baru' : isDeposit ? 'Setor Dana: ${widget.plan?.name}' : 'Cairkan Dana: ${widget.plan?.name}';
    return Container(
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(32)), border: Border(top: BorderSide(color: AppTheme.borderSlate))),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height*0.90),
      child: Column(children:[
        Stack(children:[
          Align(child: Container(margin: const EdgeInsets.only(top:10), width:40, height:4, decoration: BoxDecoration(color: AppTheme.borderSlate, borderRadius: BorderRadius.circular(20)))),
          Padding(padding: const EdgeInsets.fromLTRB(20,20,20,10), child: Row(children:[const Icon(Icons.flag_outlined, size:16, color: AppTheme.royalBlue), const SizedBox(width:8), Expanded(child: Text(title, style: const TextStyle(fontSize:13, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis)), InkWell(onTap: ()=> Navigator.pop(context), borderRadius: BorderRadius.circular(20), child: Container(width:32,height:32, decoration: BoxDecoration(color: AppTheme.bgSlate, shape: BoxShape.circle, border: Border.all(color: AppTheme.borderSlate)), child: const Icon(Icons.close, size:16)))])),
        ]),
        const Divider(height:1, color: Color(0xFFF1F5F9)),
        Expanded(child: accountsAsync.when(
          data: (accs){
            if(accs.isEmpty) return const Padding(padding: EdgeInsets.all(24), child: Text('Buat rekening dulu', textAlign: TextAlign.center));
            _accId ??= accs.first.id;
            return ListView(padding: EdgeInsets.only(left:20, right:20, top:16, bottom: MediaQuery.of(context).viewInsets.bottom+20), children:[
              if(isCreate) ...[
                const Text('Nama Rencana / Target', style: TextStyle(fontSize:11, fontWeight: FontWeight.w800)),
                const SizedBox(height:6),
                TextField(controller: _nameCtrl, decoration: const InputDecoration(hintText: 'Contoh: Pajak STNK, Dana Darurat, Qurban 2026...', hintStyle: TextStyle(fontSize:12)), style: const TextStyle(fontSize:12, fontWeight: FontWeight.w600)),
                const SizedBox(height:12),
                const Text('Target Nominal Dana (Rp)', style: TextStyle(fontSize:11, fontWeight: FontWeight.w800)),
                const SizedBox(height:6),
                TextField(controller: _targetCtrl, keyboardType: TextInputType.number, inputFormatters: [ThousandsFormatter()], style: const TextStyle(fontFamily: 'monospace', fontSize:14, fontWeight: FontWeight.w800), decoration: const InputDecoration(prefixText: 'Rp ', hintText: '0')),
                const SizedBox(height:12),
                const Text('Setoran Awal (Opsional)', style: TextStyle(fontSize:11, fontWeight: FontWeight.w800)),
                const SizedBox(height:6),
                TextField(controller: _depositCtrl, keyboardType: TextInputType.number, inputFormatters: [ThousandsFormatter()], style: const TextStyle(fontFamily: 'monospace', fontSize:12), decoration: const InputDecoration(prefixText: 'Rp ', hintText: '0')),
                const SizedBox(height:12),
                const Row(children:[Icon(Icons.wallet_outlined, size:12, color: AppTheme.royalBlue), SizedBox(width:4), Text('Rekening Sumber Dana', style: TextStyle(fontSize:11, fontWeight: FontWeight.w800))]),
                const SizedBox(height:6),
                DropdownButtonFormField<String>(value: _accId, decoration: const InputDecoration(filled: true, fillColor: AppTheme.bgSlate), items: accs.map((a)=> DropdownMenuItem(value:a.id, child: FutureBuilder<double>(future: ref.read(balanceCalculatorProvider).calculateAccountBalance(a.id), builder: (c,s)=> Text('${a.name} (Saldo: ${formatCurrency(s.data ?? 0)})', style: const TextStyle(fontSize:12))))).toList(), onChanged: (v)=> setState(()=> _accId=v)),
                const SizedBox(height:12),
                const Text('Kategori Rencana', style: TextStyle(fontSize:11, fontWeight: FontWeight.w800)),
                const SizedBox(height:6),
                TextField(controller: TextEditingController(text: _category)..selection=TextSelection.collapsed(offset: _category.length), onChanged: (v)=> _category=v, decoration: const InputDecoration(hintText: 'Kendaraan, Ibadah, Liburan, Gadget...', hintStyle: TextStyle(fontSize:12))),
                const SizedBox(height:12),
                const Row(children:[Icon(Icons.calendar_today, size:12, color: AppTheme.royalBlue), SizedBox(width:4), Text('Target Tanggal Selesai (Deadline)', style: TextStyle(fontSize:11, fontWeight: FontWeight.w800))]),
                const SizedBox(height:6),
                InkWell(onTap: ()async{ final d=await showDatePicker(context: context, initialDate: DateTime.parse(_deadline), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365*5))); if(d!=null) setState(()=> _deadline=d.toIso8601String().substring(0,10)); }, child: Container(padding: const EdgeInsets.symmetric(horizontal:12, vertical:12), decoration: BoxDecoration(color: AppTheme.bgSlate, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.borderSlate)), child: Row(children:[Text(_deadline, style: const TextStyle(fontSize:12, fontWeight: FontWeight.w600)), const Spacer(), const Icon(Icons.calendar_today, size:14, color: AppTheme.textSlate500)]))),
              ] else ...[
                const SizedBox(height:8),
                Text(isDeposit? 'Nominal Setoran (Rp)':'Nominal Pencairan (Rp)', style: const TextStyle(fontSize:11, color: AppTheme.textSlate500, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
                const SizedBox(height:8),
                TextField(controller: _opCtrl, autofocus: true, textAlign: TextAlign.center, keyboardType: TextInputType.number, inputFormatters: [ThousandsFormatter()], style: const TextStyle(fontFamily: 'monospace', fontSize:28, fontWeight: FontWeight.w900), decoration: const InputDecoration(border: InputBorder.none, hintText: '0', hintStyle: TextStyle(color: Color(0xFFCBD5E1)))),
                const SizedBox(height:12),
                Text(isDeposit? 'Diambil Dari Rekening':'Dicairkan Ke Rekening', style: const TextStyle(fontSize:11, fontWeight: FontWeight.w800)),
                const SizedBox(height:6),
                DropdownButtonFormField<String>(value: _accId, decoration: const InputDecoration(filled: true, fillColor: AppTheme.bgSlate), items: accs.map((a)=> DropdownMenuItem(value:a.id, child: Text(a.name, style: const TextStyle(fontSize:12)))).toList(), onChanged: (v)=> setState(()=> _accId=v)),
              ],
              const SizedBox(height:20),
              SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _submit, icon: const Icon(Icons.check, size:16), label: Text(isCreate? 'Simpan Rencana Alokasi' : isDeposit? 'Konfirmasi Setor Dana' : 'Konfirmasi Tarik Dana', style: const TextStyle(fontWeight: FontWeight.w800, fontSize:13)), style: FilledButton.styleFrom(backgroundColor: AppTheme.royalBlue, padding: const EdgeInsets.symmetric(vertical:14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))))),
            ]);
          },
          loading: ()=> const SizedBox(height:100, child: Center(child: CircularProgressIndicator())),
          error: (e,_)=> Padding(padding: const EdgeInsets.all(16), child: Text('Error $e')),
        )),
      ]),
    );
  }
}
