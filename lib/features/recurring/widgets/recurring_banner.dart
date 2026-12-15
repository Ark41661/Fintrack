import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';

class RecurringBanner extends ConsumerWidget {
  const RecurringBanner({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recurringAsync = ref.watch(recurringProvider);
    final txsAsync = ref.watch(transactionsProvider);
    final txs = txsAsync.maybeWhen(data: (l)=> l, orElse: ()=> <Transaction>[]);
    return recurringAsync.when(
      data: (list) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final items = <Map<String,dynamic>>[];
        for(final r in list){
          // cek sudah dibayar bulan ini? jika ada transaksi tagihan rutin: nama yang sama di bulan ini, anggap lunas
          final paidThisMonth = txs.any((t)=> t.note.contains(r.name) && t.date.month==now.month && t.date.year==now.year && (t.amount - r.amount).abs()<0.01);
          if(paidThisMonth) continue;
          final thisDue = DateTime(now.year, now.month, r.dayOfMonth.clamp(1, 28));
          int diff;
          bool isOverdue = false;
          if(thisDue.isBefore(today)){
            diff = today.difference(thisDue).inDays; // overdue days
            isOverdue = true;
            if(diff>30) continue;
          } else {
            diff = thisDue.difference(today).inDays;
          }
          if(isOverdue){
            items.add({'r': r, 'diff': diff, 'isOverdue': true});
          } else if(diff<=7){
            items.add({'r': r, 'diff': diff, 'isOverdue': false});
          }
        }
        if(items.isEmpty) return const SizedBox.shrink();
        // sort: overdue first, then nearest due
        items.sort((a,b){
          if(a['isOverdue'] && !b['isOverdue']) return -1;
          if(!a['isOverdue'] && b['isOverdue']) return 1;
          return (a['diff'] as int).compareTo(b['diff'] as int);
        });
        return Column(
          children: items.take(2).map((e){
            final r = e['r'] as RecurringTransaction;
            final diff = e['diff'] as int;
            final isOverdue = e['isOverdue'] as bool;
            final isToday = !isOverdue && diff==0;
            Color bg1, bg2, border, iconBg, iconCol, textCol;
            String msg;
            if(isOverdue){
              bg1 = const Color(0xFFFEF2F2); bg2 = const Color(0xFFFFF1F2); border = const Color(0xFFFECDD3); iconBg = AppTheme.roseBg; iconCol = AppTheme.rose; textCol = AppTheme.roseText;
              msg = 'Terlambat $diff hari! Segera selesaikan pembayaran • ${formatCurrency(r.amount)}';
            } else if(isToday){
              bg1 = const Color(0xFFFFF7ED); bg2 = const Color(0xFFFFFBEB); border = const Color(0xFFFDBA74); iconBg = const Color(0xFFFFEDD5); iconCol = const Color(0xFFEA580C); textCol = const Color(0xFF9A3412);
              msg = 'Jatuh tempo HARI INI • ${formatCurrency(r.amount)}';
            } else {
              bg1 = const Color(0xFFFFFBEB); bg2 = const Color(0xFFFFF7ED); border = const Color(0xFFFDE68A); iconBg = AppTheme.amberBg; iconCol = AppTheme.amber; textCol = AppTheme.amberText;
              msg = '${r.name} jatuh tempo $diff hari lagi • ${formatCurrency(r.amount)}';
              if(diff<=3) msg = '${r.name} jatuh tempo $diff hari lagi • ${formatCurrency(r.amount)}';
            }
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [bg1, bg2]),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: border),
              ),
              child: Row(children:[
                Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)), child: Icon(isOverdue? Icons.error_outline : isToday? Icons.warning_amber_rounded : Icons.schedule, size:16, color: iconCol)),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children:[
                  Text(r.name, style: const TextStyle(fontSize:12, fontWeight: FontWeight.w800)),
                  const SizedBox(height:2),
                  Text(isOverdue? msg : (isToday? msg : msg), style: TextStyle(fontSize:11, color: textCol, fontWeight: FontWeight.w600)),
                ])),
                FilledButton(
                  onPressed: () => _payNow(context, ref, r, isOverdue: isOverdue),
                  style: FilledButton.styleFrom(backgroundColor: isOverdue? AppTheme.rose : isToday? const Color(0xFFEA580C) : AppTheme.royalBlue, padding: const EdgeInsets.symmetric(horizontal:12, vertical:8), minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: const Text('Bayar Sekarang', style: TextStyle(fontSize:11, fontWeight: FontWeight.w800)),
                ),
              ]),
            );
          }).toList(),
        );
      },
      loading: ()=> const SizedBox.shrink(),
      error: (_,__)=> const SizedBox.shrink(),
    );
  }

  Future<void> _payNow(BuildContext context, WidgetRef ref, RecurringTransaction r, {bool isOverdue=false}) async {
    final acc = await ref.read(databaseProvider).getAccountById(r.accountId);
    final confirm = await showDialog<bool>(context: context, builder: (ctx)=> AlertDialog(
      title: Text('Bayar ${r.name}?'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children:[
        Text('Rekening: ${acc?.name ?? 'Rekening'}'),
        const SizedBox(height:4),
        Text('Nominal: ${formatCurrency(r.amount)}', style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace')),
        const SizedBox(height:8),
        Text(isOverdue? 'Tagihan terlambat – saldo akan dikurangi dan status bulan ini jadi Lunas.' : 'Saldo di ${acc?.name ?? 'rekening'} akan berkurang. Tagihan otomatis reset untuk bulan berikutnya.'),
      ]),
      actions: [TextButton(onPressed: ()=> Navigator.pop(ctx,false), child: const Text('Batal')), FilledButton(onPressed: ()=> Navigator.pop(ctx,true), child: const Text('Konfirmasi Bayar'))],
    ));
    if(confirm!=true) return;
    try{
      final catId = r.categoryId ?? (await ref.read(databaseProvider).getCategoryByName('Tagihan & Utilitas'))?.id ?? (await ref.read(databaseProvider).getCategoryByName('Lainnya'))?.id ?? '';
      await ref.read(transactionServiceProvider).addExpense(accountId: r.accountId, amount: r.amount, categoryId: catId, date: DateTime.now(), note: 'Tagihan rutin: ${r.name}');
      ref.invalidate(transactionsProvider);
      ref.invalidate(financialSummaryProvider);
      if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${r.name} lunas • saldo terupdate')));
    }catch(e){ if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e'))); }
  }
}
