import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/delete_verification_modal.dart';
import 'package:go_router/go_router.dart';

Future<void> showTransactionDetailModal(BuildContext context, WidgetRef ref, Transaction tx) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _DetailSheet(tx: tx),
  );
}

class _DetailSheet extends ConsumerWidget {
  const _DetailSheet({required this.tx});
  final Transaction tx;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isIncome = tx.type=='income';
    final isTransfer = tx.type=='transfer';
    return Container(
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24)), border: Border(top: BorderSide(color: AppTheme.borderSlate))),
      padding: EdgeInsets.only(left:16, right:16, top:12, bottom: MediaQuery.of(context).viewInsets.bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children:[
        Center(child: Container(width:40, height:4, decoration: BoxDecoration(color: AppTheme.borderSlate, borderRadius: BorderRadius.circular(20)))),
        const SizedBox(height:12),
        Row(children:[
          Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: isIncome? AppTheme.emeraldBg: isTransfer? AppTheme.royalBlueSoftBg: AppTheme.roseBg, borderRadius: BorderRadius.circular(10)), child: Icon(isIncome? Icons.arrow_downward: isTransfer? Icons.swap_horiz: Icons.arrow_upward, size:16, color: isIncome? AppTheme.emerald: isTransfer? AppTheme.royalBlue: AppTheme.rose)),
          const SizedBox(width:10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children:[
            Text(tx.note.isEmpty? tx.type : tx.note, style: const TextStyle(fontSize:14, fontWeight: FontWeight.w800)),
            Text(date_util.formatDate(tx.date), style: const TextStyle(fontSize:11, color: AppTheme.textSlate500)),
          ])),
          Text('${isIncome? '+': isTransfer? '': '-'}${formatCurrency(tx.amount)}', style: TextStyle(fontFamily: 'monospace', fontSize:14, fontWeight: FontWeight.w900, color: isIncome? AppTheme.emerald: isTransfer? AppTheme.royalBlue: AppTheme.rose)),
        ]),
        const SizedBox(height:16),
        const Divider(height:1, color: AppTheme.borderSlate),
        const SizedBox(height:12),
        _RowInfo(label: 'Tipe', value: tx.type),
        FutureBuilder<Account?>(future: ref.read(databaseProvider).getAccountById(tx.accountId), builder: (c,s)=> _RowInfo(label: isTransfer? 'Dari' : 'Rekening', value: s.data?.name ?? tx.accountId)),
        if(isTransfer && tx.toAccountId!=null)
          FutureBuilder<Account?>(future: ref.read(databaseProvider).getAccountById(tx.toAccountId!), builder: (c,s)=> _RowInfo(label: 'Ke', value: s.data?.name ?? tx.toAccountId!)),
        if(tx.categoryId!=null)
          FutureBuilder<Category?>(future: ref.read(databaseProvider).getCategoryById(tx.categoryId!), builder: (c,s)=> _RowInfo(label: 'Kategori', value: s.data?.name ?? '-')),
        if(tx.planId!=null)
          FutureBuilder<PlanAllocation?>(future: ref.read(databaseProvider).getPlanById(tx.planId!), builder: (c,s){
            final p=s.data;
            if(p==null) return const SizedBox.shrink();
            return Column(children:[
              _RowInfo(label: 'Rencana', value: p.name),
              const SizedBox(height:6),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: AppTheme.bgSlate, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.borderSlate)),
                child: Row(children:[
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children:[const Text('Deadline Rencana', style: TextStyle(fontSize:10, color: AppTheme.textSlate500)), Text(date_util.formatDate(p.deadline), style: const TextStyle(fontSize:12, fontWeight: FontWeight.w700))])),
                  TextButton(onPressed: (){
                    Navigator.pop(context);
                    context.push('/plans/${p.id}/edit');
                  }, child: const Text('Ganti Deadline', style: TextStyle(fontSize:11, fontWeight: FontWeight.w700))),
                ]),
              ),
            ]);
          }),
        _RowInfo(label: 'Catatan', value: tx.note.isEmpty? '-' : tx.note),
        if(tx.feeAmount>0) _RowInfo(label: 'Biaya Admin', value: formatCurrency(tx.feeAmount)),
        const SizedBox(height:16),
        Row(children:[
          Expanded(child: OutlinedButton.icon(onPressed: (){ Navigator.pop(context); context.push('/transaction/new'); }, icon: const Icon(Icons.edit_outlined, size:14), label: const Text('Edit', style: TextStyle(fontSize:12)))),
          const SizedBox(width:10),
          Expanded(child: FilledButton.icon(onPressed: (){ Navigator.pop(context); showDeleteVerificationModal(context, ref, tx); }, icon: const Icon(Icons.delete_outline, size:14), label: const Text('Hapus', style: TextStyle(fontSize:12)), style: FilledButton.styleFrom(backgroundColor: AppTheme.rose))),
        ]),
      ]),
    );
  }

  Widget _RowInfo({required String label, required String value}){
    return Padding(
      padding: const EdgeInsets.only(bottom:8),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children:[
        Text(label, style: const TextStyle(fontSize:11, color: AppTheme.textSlate500)),
        Flexible(child: Text(value, style: const TextStyle(fontSize:11, fontWeight: FontWeight.w700), textAlign: TextAlign.right)),
      ]),
    );
  }
}
