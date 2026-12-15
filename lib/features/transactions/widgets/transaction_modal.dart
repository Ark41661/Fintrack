import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/app_alert.dart';

Future<void> showTransactionModal(BuildContext context, WidgetRef ref, {String initialType = 'expense'}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TransactionModal(initialType: initialType),
  );
}

class _TransactionModal extends ConsumerStatefulWidget {
  const _TransactionModal({this.initialType = 'expense'});
  final String initialType;
  @override
  ConsumerState<_TransactionModal> createState() => _TransactionModalState();
}

class _TransactionModalState extends ConsumerState<_TransactionModal> {
  late String _type;
  final _amountCtrl = TextEditingController();
  String? _accId, _toAccId, _catId;
  final _noteCtrl = TextEditingController();
  DateTime _date = DateTime.now();
  bool _loading = false;

  double get _amount => double.tryParse(_amountCtrl.text.replaceAll(RegExp(r'[^0-9]'),'')) ?? 0;

  @override
  void initState(){ super.initState(); _type = widget.initialType; }

  Future<void> _save() async {
    if(_amount<=0){ await showErrorAlert(context, title: 'Nominal Wajib', message: 'Mohon masukkan nominal transaksi minimal Rp 1.000'); return; }
    if(_accId==null){ await showErrorAlert(context, title: 'Rekening Belum Dipilih', message: 'Mohon pilih rekening asal untuk transaksi.'); return; }
    if(_type!='transfer' && _catId==null){ await showErrorAlert(context, title: 'Kategori Error', message: 'Kategori belum tersedia. Tutup aplikasi dan buka lagi untuk memuat ulang kategori, atau Reset Database di Pengaturan.'); return; }
    if(_type=='transfer' && _accId==_toAccId){ await showErrorAlert(context, title: 'Rekening Sama', message: 'Rekening tujuan tidak boleh sama dengan rekening asal.'); return; }
    setState(()=> _loading=true);
    try{
      final svc = ref.read(transactionServiceProvider);
      if(_type=='income'){
        await svc.addIncome(accountId: _accId!, amount: _amount, categoryId: _catId!, date: _date, note: _noteCtrl.text.trim());
      } else if(_type=='expense'){
        await svc.addExpense(accountId: _accId!, amount: _amount, categoryId: _catId!, date: _date, note: _noteCtrl.text.trim());
      } else {
        await svc.addTransfer(fromAccountId: _accId!, toAccountId: _toAccId!, amount: _amount, date: _date, note: _noteCtrl.text.trim());
      }
      invalidateFinancialData(ref);
      if(mounted) Navigator.pop(context);
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Transaksi ${formatRupiah(_amount)} disimpan'), backgroundColor: AppTheme.emerald));
    }catch(e){ if(mounted) await showErrorAlert(context, title: 'Gagal Menyimpan', message: e.toString()); }
    finally{ if(mounted) setState(()=> _loading=false); }
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final expenseCats = ref.watch(expenseCategoriesProvider);
    final incomeCats = ref.watch(incomeCategoriesProvider);
    final plansAsync = ref.watch(plansProvider);

    return Container(
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(32)), border: Border(top: BorderSide(color: AppTheme.borderSlate))),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height*0.92),
      child: Column(children:[
        Stack(children:[
          Align(child: Container(margin: const EdgeInsets.only(top:10), width:40, height:4, decoration: BoxDecoration(color: AppTheme.borderSlate, borderRadius: BorderRadius.circular(20)))),
          Padding(padding: const EdgeInsets.fromLTRB(20,18,20,10), child: Row(children:[const Expanded(child: Text('Catat Transaksi Cepat', style: TextStyle(fontSize:13, fontWeight: FontWeight.w800))), InkWell(onTap: ()=> Navigator.pop(context), borderRadius: BorderRadius.circular(20), child: Container(width:32,height:32, decoration: BoxDecoration(color: AppTheme.bgSlate, shape: BoxShape.circle, border: Border.all(color: AppTheme.borderSlate)), child: const Icon(Icons.close, size:16)))])),
        ]),
        const Divider(height:1, color: Color(0xFFF1F5F9)),
        Expanded(child: SingleChildScrollView(
          padding: EdgeInsets.only(left:20, right:20, top:16, bottom: MediaQuery.of(context).viewInsets.bottom+20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children:[
            // type tabs
            Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: AppTheme.bgSlate, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppTheme.borderSlate)), child: Row(children:[
              _TabBtn(icon: Icons.arrow_upward, label: 'Pengeluaran', selected: _type=='expense', color: AppTheme.rose, onTap: ()=> setState(()=> _type='expense')),
              _TabBtn(icon: Icons.arrow_downward, label: 'Pemasukan', selected: _type=='income', color: AppTheme.emerald, onTap: ()=> setState(()=> _type='income')),
              _TabBtn(icon: Icons.swap_horiz, label: 'Transfer', selected: _type=='transfer', color: AppTheme.royalBlue, onTap: ()=> setState(()=> _type='transfer')),
            ])),
            const SizedBox(height: 16),
            const Center(child: Text('Nominal Transaksi (Rp)', style: TextStyle(fontSize:11, color: AppTheme.textSlate500, fontWeight: FontWeight.w600))),
            const SizedBox(height:6),
            TextField(
              controller: _amountCtrl,
              autofocus: true,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsFormatter()],
              style: const TextStyle(fontFamily: 'monospace', fontSize:28, fontWeight: FontWeight.w900),
              decoration: const InputDecoration(border: InputBorder.none, hintText: '0', hintStyle: TextStyle(color: Color(0xFFCBD5E1))),
              onChanged: (_)=> setState((){}),
            ),
            const SizedBox(height:6),
            // quick chips
            Wrap(alignment: WrapAlignment.center, spacing:6, runSpacing:6, children:[
              for(final c in [['+10rb',10000],['+50rb',50000],['+100rb',100000],['+500rb',500000],['+1jt',1000000]])
                InkWell(
                  onTap: (){
                    final cur = _amount;
                    final next = cur + (c[1] as int);
                    _amountCtrl.text = formatRupiahNoSymbol(next);
                    setState((){});
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(padding: const EdgeInsets.symmetric(horizontal:10, vertical:6), decoration: BoxDecoration(color: AppTheme.royalBlueSoftBg, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppTheme.royalBlueSoftBorder)), child: Text(c[0] as String, style: const TextStyle(fontSize:11, fontWeight: FontWeight.w800, color: AppTheme.royalBlue))),
                ),
            ]),
            const SizedBox(height:16),
            // account
            Row(children:[const Icon(Icons.wallet_outlined, size:12, color: AppTheme.royalBlue), const SizedBox(width:4), Text(_type=='transfer' ? 'Dari Rekening Asal' : 'Pilih Rekening', style: const TextStyle(fontSize:11, fontWeight: FontWeight.w800))]),
            const SizedBox(height:6),
            accountsAsync.when(
              data: (accs){
                if(accs.isEmpty) return Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: AppTheme.bgSlate, borderRadius: BorderRadius.circular(12)), child: const Text('Buat rekening dulu'));
                _accId ??= accs.first.id;
                // keep _toAccId different
                if(_toAccId==null || _toAccId==_accId){
                  final other = accs.firstWhere((a)=> a.id != _accId, orElse: ()=> accs.first);
                  _toAccId = other.id;
                }
                return DropdownButtonFormField<String>(
                  value: accs.any((a)=> a.id==_accId) ? _accId : null,
                  decoration: const InputDecoration(filled: true, fillColor: AppTheme.bgSlate),
                  items: accs.map((a)=> DropdownMenuItem(value:a.id, child: FutureBuilder<double>(future: ref.read(balanceCalculatorProvider).calculateAccountBalance(a.id), builder: (c,s)=> Text('${a.name} (Saldo: ${formatRupiah(s.data ?? 0)})', style: const TextStyle(fontSize:11))))).toList(),
                  onChanged: (v)=> setState(()=> _accId=v),
                );
              },
              loading: ()=> const CircularProgressIndicator(),
              error: (e,_)=> Text('Error $e'),
            ),
            if(_type=='transfer') ...[
              const SizedBox(height:12),
              const Row(children:[Icon(Icons.swap_horiz, size:12, color: AppTheme.royalBlue), SizedBox(width:4), Text('Ke Rekening Tujuan', style: TextStyle(fontSize:11, fontWeight: FontWeight.w800))]),
              const SizedBox(height:6),
              accountsAsync.when(
                data: (accs){
                  final filtered = accs.where((a)=> a.id != _accId).toList();
                  return DropdownButtonFormField<String>(
                    value: filtered.any((a)=> a.id==_toAccId) ? _toAccId : null,
                    decoration: const InputDecoration(filled: true, fillColor: AppTheme.bgSlate),
                    items: filtered.map((a)=> DropdownMenuItem(value:a.id, child: Text(a.name, style: const TextStyle(fontSize:11)))).toList(),
                    onChanged: (v)=> setState(()=> _toAccId=v),
                  );
                },
                loading: ()=> const SizedBox.shrink(),
                error: (_,__)=> const SizedBox.shrink(),
              ),
            ],
            if(_type!='transfer') ...[
              const SizedBox(height:12),
              const Row(children:[Icon(Icons.label_outline, size:12, color: AppTheme.royalBlue), SizedBox(width:4), Text('Kategori', style: TextStyle(fontSize:11, fontWeight: FontWeight.w800))]),
              const SizedBox(height:6),
              (_type=='income' ? incomeCats : expenseCats).when(
                data: (cats){
                  if(cats.isEmpty) return const Text('Tidak ada kategori');
                  _catId ??= cats.first.id;
                  return Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: AppTheme.bgSlate, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppTheme.borderSlate)),
                    child: GridView.count(
                      crossAxisCount: 4, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing:6, crossAxisSpacing:6, childAspectRatio: 0.85,
                      children: cats.map((cat){
                        final sel = _catId==cat.id;
                        return InkWell(
                          onTap: ()=> setState(()=> _catId=cat.id),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            decoration: BoxDecoration(color: sel? AppTheme.royalBlue: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: sel? AppTheme.royalBlue: AppTheme.borderSlate)),
                            padding: const EdgeInsets.symmetric(vertical:8, horizontal:4),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children:[
                              Icon(iconFromName(cat.icon), size:16, color: sel? Colors.white: AppTheme.textSlate600),
                              const SizedBox(height:4),
                              Text(cat.name, style: TextStyle(fontSize:9, fontWeight: FontWeight.w700, color: sel? Colors.white: AppTheme.textSlate600), textAlign: TextAlign.center, maxLines:1, overflow: TextOverflow.ellipsis),
                            ]),
                          ),
                        );
                      }).toList(),
                    ),
                  );
                },
                loading: ()=> const CircularProgressIndicator(),
                error: (e,_)=> Text('Error $e'),
              ),

            ],
            const SizedBox(height:12),
            const Row(children:[Icon(Icons.note_outlined, size:12, color: AppTheme.royalBlue), SizedBox(width:4), Text('Catatan Transaksi (Opsional)', style: TextStyle(fontSize:11, fontWeight: FontWeight.w800))]),
            const SizedBox(height:6),
            TextField(controller: _noteCtrl, decoration: const InputDecoration(hintText: 'Contoh: Makan Siang, Bensin, Gaji Bulanan...', hintStyle: TextStyle(fontSize:11))),
            const SizedBox(height:12),
            const Row(children:[Icon(Icons.calendar_today, size:12, color: AppTheme.royalBlue), SizedBox(width:4), Text('Tanggal', style: TextStyle(fontSize:11, fontWeight: FontWeight.w800))]),
            const SizedBox(height:6),
            InkWell(
              onTap: () async {
                final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days:365)));
                if(d!=null) setState(()=> _date=d);
              },
              child: Container(padding: const EdgeInsets.symmetric(horizontal:12, vertical:12), decoration: BoxDecoration(color: AppTheme.bgSlate, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.borderSlate)), child: Row(children:[Text('${_date.day}/${_date.month}/${_date.year}', style: const TextStyle(fontSize:12, fontWeight: FontWeight.w600)), const Spacer(), const Icon(Icons.calendar_today, size:14, color: AppTheme.textSlate500)])),
            ),
            const SizedBox(height:20),
            SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _loading? null: _save, icon: _loading? const SizedBox(width:16,height:16, child: CircularProgressIndicator(strokeWidth:2, color: Colors.white)): const Icon(Icons.check, size:16), label: const Text('Simpan Transaksi', style: TextStyle(fontWeight: FontWeight.w800, fontSize:13)), style: FilledButton.styleFrom(backgroundColor: AppTheme.royalBlue, padding: const EdgeInsets.symmetric(vertical:14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))))),
          ]),
        )),
      ]),
    );
  }
}

IconData iconFromName(String name) => switch(name){
  'restaurant' => Icons.restaurant, 'directions_car' => Icons.directions_car, 'shopping_bag' => Icons.shopping_bag, 'receipt_long' => Icons.receipt_long, 'school' => Icons.school, 'local_hospital' => Icons.local_hospital, 'movie' => Icons.movie, 'home' => Icons.home, 'credit_card' => Icons.credit_card, 'account_balance' => Icons.account_balance, 'favorite' => Icons.favorite, 'payments' => Icons.payments, 'tune' => Icons.tune, 'more_horiz' => Icons.more_horiz, 'work' => Icons.work, 'card_giftcard' => Icons.card_giftcard, 'laptop' => Icons.laptop, 'trending_up' => Icons.trending_up, 'redeem' => Icons.redeem, 'sell' => Icons.sell, _ => Icons.category,
};

class _TabBtn extends StatelessWidget {
  const _TabBtn({required this.icon, required this.label, required this.selected, required this.color, required this.onTap});
  final IconData icon; final String label; final bool selected; final Color color; final VoidCallback onTap;
  @override
  Widget build(BuildContext context){
    return Expanded(child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(12), child: Container(padding: const EdgeInsets.symmetric(vertical:8), decoration: BoxDecoration(color: selected? color: Colors.transparent, borderRadius: BorderRadius.circular(12)), child: Row(mainAxisAlignment: MainAxisAlignment.center, children:[Icon(icon, size:12, color: selected? Colors.white: AppTheme.textSlate600), const SizedBox(width:4), Text(label, style: TextStyle(fontSize:11, fontWeight: FontWeight.w800, color: selected? Colors.white: AppTheme.textSlate600))]))));
  }
}
