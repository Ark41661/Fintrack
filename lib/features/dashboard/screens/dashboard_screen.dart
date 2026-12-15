import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/domain/services/balance_calculator.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/delete_verification_modal.dart';
import 'package:fintrack/features/plans/widgets/plan_modal.dart';
import 'package:fintrack/features/transactions/widgets/transaction_detail_modal.dart';
import 'package:fintrack/features/transactions/widgets/transaction_modal.dart';
import 'package:fintrack/features/transactions/widgets/transfer_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});
  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool _historyExpanded = false;

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(financialSummaryProvider);
    final txsAsync = ref.watch(transactionsProvider);
    final visible = ref.watch(balanceVisibleProvider);
    final profileAsync = ref.watch(profileNameProvider);

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: RefreshIndicator(
        onRefresh: () async => invalidateFinancialData(ref),
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _Header(profileAsync: profileAsync, visible: visible)),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
              sliver: SliverList.list(children: [
                summaryAsync.when(
                  data: (s) => _HeroCard(summary: s, visible: visible, accountsCountAsync: ref.watch(allAccountsProvider)),
                  loading: () => const SizedBox(height: 220, child: Center(child: CircularProgressIndicator())),
                  error: (e, _) => _ErrorCard(msg: e.toString()),
                ),
                const SizedBox(height: 14),
                const _ActionGrid(),
                const SizedBox(height: 12),
                const _PengingatPenting(),
                const SizedBox(height: 12),
                const _RencanaAktif(),
                const SizedBox(height: 12),
                _HistoryCollapsible(visible: visible, expanded: _historyExpanded, onToggle: () => setState(() => _historyExpanded = !_historyExpanded), txsAsync: txsAsync),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.profileAsync, required this.visible});
  final AsyncValue<String> profileAsync;
  final bool visible;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      color: AppTheme.bgSlate,
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 8, left: 16, right: 16, bottom: 8),
      child: Row(children: [
        Expanded(
          child: profileAsync.when(
            data: (name) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Halo, $name 👋', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.textSlate900)),
              const Text('Kelola keuanganmu dengan cerdas', style: TextStyle(fontSize: 12, color: AppTheme.textSlate500)),
            ]),
            loading: () => const Text('Halo 👋', style: TextStyle(fontWeight: FontWeight.w700)),
            error: (_, __) => const Text('Halo 👋', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
        IconButton(
          onPressed: () => ref.read(balanceVisibleProvider.notifier).state = !visible,
          icon: Icon(visible ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: AppTheme.textSlate600, size: 18),
          style: IconButton.styleFrom(backgroundColor: Colors.white, side: const BorderSide(color: AppTheme.borderSlate), minimumSize: const Size(36, 36)),
        ),
      ]),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.summary, required this.visible, required this.accountsCountAsync});
  final FinancialSummary summary;
  final bool visible;
  final AsyncValue<List<Account>> accountsCountAsync;

  @override
  Widget build(BuildContext context) {
    final total = summary.totalBalance;
    final allocated = summary.allocatedFunds;
    final safe = summary.freeCash;
    final pctAllocated = total > 0 ? ((allocated / total) * 100).round().clamp(0, 100) : 0;
    final pctSafe = 100 - pctAllocated;
    final count = accountsCountAsync.maybeWhen(data: (l) => l.where((a)=>a.isActive).length, orElse: ()=> 0);

    String mask(double v, {bool compact=false}) => visible ? (compact ? formatCompactCurrency(v) : formatCurrency(v)) : '••••';

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2563EB), Color(0xFF3730A3)]),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: const Color(0xFF2563EB).withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Stack(children: [
        Positioned(right: -30, top: -30, child: Container(width: 140, height: 140, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), shape: BoxShape.circle))),
        Positioned(left: -20, bottom: -20, child: Container(width: 120, height: 120, decoration: BoxDecoration(color: const Color(0xFF6366F1).withValues(alpha: 0.20), shape: BoxShape.circle))),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.wallet_outlined, size: 14, color: Color(0xFFBFDBFE)),
              const SizedBox(width: 6),
              const Text('TOTAL KEKAYAAN BERSIH', style: TextStyle(color: Color(0xFFDBEAFE), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
              const Spacer(),
              Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white.withValues(alpha: 0.20))), child: Text('$count Akun Terhubung', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600))),
            ]),
            const SizedBox(height: 10),
            Text(mask(total), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900, fontFamily: 'monospace', letterSpacing: -0.5)),
            const SizedBox(height: 14),
            // Safe-to-spend banner
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white.withValues(alpha: 0.20))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const Row(children: [Icon(Icons.verified_user_outlined, size: 14, color: Color(0xFF6EE7B7)), SizedBox(width: 6), Text('Safe-to-Spend (Saldo Bebas)', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800))]),
                  Text(mask(safe), style: const TextStyle(color: Color(0xFFA7F3D0), fontSize: 12, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
                ]),
                const SizedBox(height: 4),
                const Text('Uang yang aman dibelanjakan tanpa mengganggu dana rencana atau alokasi tabungan.', style: TextStyle(color: Color(0xFFDBEAFE), fontSize: 11, height: 1.4)),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: LinearProgressIndicator(
                    value: (pctSafe / 100).clamp(0, 1).toDouble(),
                    minHeight: 10,
                    backgroundColor: Colors.black.withValues(alpha: 0.20),
                    valueColor: const AlwaysStoppedAnimation(Color(0xFFF97316)),
                  ),
                ),
                const SizedBox(height: 6),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('● Bebas: $pctSafe%', style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 10, fontWeight: FontWeight.w700)),
                  Text('● Rencana: ${mask(allocated, compact: true)} ($pctAllocated%)', style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 10, fontWeight: FontWeight.w700)),
                ]),
              ]),
            ),
            const SizedBox(height: 12),
            Container(height: 1, color: Colors.white.withValues(alpha: 0.15)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _MiniStat(icon: Icons.arrow_downward, color: const Color(0xFF34D399), bg: const Color(0xFF34D399).withValues(alpha: 0.20), border: const Color(0xFF6EE7B7).withValues(alpha: 0.30), label: 'Masuk (Bln Ini)', amount: mask(summary.monthlyIncome, compact: true))),
              const SizedBox(width: 10),
              Expanded(child: _MiniStat(icon: Icons.arrow_upward, color: const Color(0xFFFB7185), bg: const Color(0xFFFB7185).withValues(alpha: 0.20), border: const Color(0xFFFDA4AF).withValues(alpha: 0.30), label: 'Keluar (Bln Ini)', amount: mask(summary.monthlyExpense, compact: true))),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.icon, required this.color, required this.bg, required this.border, required this.label, required this.amount});
  final IconData icon; final Color color; final Color bg; final Color border; final String label; final String amount;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white.withValues(alpha: 0.10))),
      child: Row(children: [
        Container(width: 32, height: 32, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: border)), child: Icon(icon, size: 16, color: color)),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: const TextStyle(color: Color(0xFFDBEAFE), fontSize: 10), overflow: TextOverflow.ellipsis), const SizedBox(height: 2), Text(amount, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800, fontFamily: 'monospace'), overflow: TextOverflow.ellipsis)])),
      ]),
    );
  }
}

class _PengingatPenting extends ConsumerWidget {
  const _PengingatPenting();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final monthKey = '${now.year}-${now.month.toString().padLeft(2,'0')}';
    final recurringAsync = ref.watch(recurringProvider);
    final budgetsAsync = ref.watch(budgetsProvider(now));
    final txsAsync = ref.watch(transactionsProvider);
    final categoriesAsync = ref.watch(expenseCategoriesProvider);

    return FutureBuilder<List<Transaction>>(
      future: ref.read(databaseProvider).getAllTransactions(),
      builder: (c, txSnap) {
        final txs = txSnap.data ?? [];
        final thisMonth = txs.where((tx){ final d=tx.date; return d.month==now.month && d.year==now.year; }).toList();
        // billAlerts
        final bills = recurringAsync.maybeWhen(data: (list){
          final filtered = list.where((b)=> b.isActive).map((b){
            final due = DateTime(now.year, now.month, b.dayOfMonth.clamp(1,28));
            final today = DateTime(now.year, now.month, now.day);
            final days = due.difference(today).inDays;
            return {'bill':b,'days':days};
          }).where((e)=> (e['days'] as int) >= -7 && (e['days'] as int) <= 3).toList()..sort((a,b)=> (a['days'] as int).compareTo(b['days'] as int));
          return filtered;
        }, orElse: ()=> []);
        // budgetAlerts
        final budgets = budgetsAsync.maybeWhen(data: (list){
          final cats = categoriesAsync.maybeWhen(data: (c)=> c, orElse: ()=> <Category>[]);
          return list.where((b)=> b.month==now.month+1 || b.month==now.month).map((b){
            final spent = thisMonth.where((tx)=> tx.type=='expense' && tx.categoryId==b.categoryId).fold<double>(0,(a,x)=> a+x.amount);
            final pct = b.amount>0 ? (spent/b.amount*100).round() : 0;
            return {'budget':b,'pct':pct,'cat':cats.where((x)=> x.id==b.categoryId).firstOrNull};
          }).where((e)=> (e['pct'] as int) >=70).toList()..sort((a,b)=> (b['pct'] as int).compareTo(a['pct'] as int));
        }, orElse: ()=> []);

        final hasBill = bills.isNotEmpty;
        final hasBudget = budgets.isNotEmpty;
        if(!hasBill && !hasBudget) return const SizedBox.shrink();

        String money(double v)=> ref.watch(balanceVisibleProvider) ? formatCurrency(v) : '••••';

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [const Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xFFD97706)), const SizedBox(width: 6), const Text('PENGINGAT PENTING', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.5))]),
            const SizedBox(height: 12),
            for(final e in bills.take(2))
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFFDE68A))),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text((e['bill'] as RecurringTransaction).name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF92400E))),
                    Text('${(e['days'] as int)<0 ? 'Telat ${(e['days'] as int).abs()} hari' : (e['days'] as int)==0 ? 'Jatuh tempo hari ini' : '${e['days']} hari lagi'} - ${money((e['bill'] as RecurringTransaction).amount)}', style: const TextStyle(fontSize: 10, color: Color(0xFFB45309))),
                  ])),
                  FilledButton(onPressed: () async {
                    final b = e['bill'] as RecurringTransaction;
                    await ref.read(transactionServiceProvider).addExpense(accountId: b.accountId, amount: b.amount, categoryId: b.categoryId ?? '', date: DateTime.now(), note: 'Tagihan rutin: ${b.name}');
                    invalidateFinancialData(ref);
                    if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${b.name} dibayar')));
                  }, style: FilledButton.styleFrom(backgroundColor: AppTheme.royalBlue, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), minimumSize: Size.zero), child: const Text('Bayar', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                ]),
              ),
            for(final e in budgets.take(2))
              InkWell(
                onTap: ()=> context.go('/plans'),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppTheme.roseBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFFECDD3))),
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(((e['cat'] as Category?)?.name ?? 'Budget kategori'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.roseText)),
                      Text('${e['pct']}% terpakai dari batas bulanan', style: const TextStyle(fontSize: 10, color: AppTheme.rose)),
                    ])),
                    const Icon(Icons.bar_chart_rounded, size: 16, color: AppTheme.rose),
                  ]),
                ),
              ),
          ]),
        );
      },
    );
  }
}

class _RencanaAktif extends ConsumerWidget {
  const _RencanaAktif();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plansAsync = ref.watch(plansProvider);
    final visible = ref.watch(balanceVisibleProvider);
    return plansAsync.maybeWhen(
      data: (plans){
        final active = plans.where((p)=> p.status=='active').toList();
        if(active.isEmpty) return const SizedBox.shrink();
        final first = active.first;
        final pct = first.targetAmount>0 ? ((first.currentAmount/first.targetAmount)*100).round().clamp(0,100) : 0;
        final days = date_util.daysUntil(first.deadline);
        final label = days<0 ? 'Terlewat ${-days} hari' : days==0 ? 'Hari ini' : '$days hari lagi';
        String money(double v, {bool compact=false})=> visible? (compact? formatCompactCurrency(v): formatCurrency(v)):'••••';
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [const Icon(Icons.flag_outlined, size: 16, color: AppTheme.royalBlue), const SizedBox(width: 6), const Text('RENCANA AKTIF', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.5)), const Spacer(), InkWell(onTap: ()=> context.go('/plans'), child: const Row(children: [Text('Kelola', style: TextStyle(fontSize: 12, color: AppTheme.royalBlue, fontWeight: FontWeight.w700)), Icon(Icons.chevron_right, size: 14, color: AppTheme.royalBlue)]))]),
            const SizedBox(height: 12),
            Row(children: [Expanded(child: Text(first.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12), overflow: TextOverflow.ellipsis)), Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: AppTheme.royalBlueSoftBg, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.royalBlueSoftBorder)), child: Text(label, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppTheme.royalBlue)))]),
            const SizedBox(height: 6),
            Row(children: [Text(money(first.currentAmount), style: const TextStyle(fontFamily: 'monospace', fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.royalBlue)), const Text(' / ', style: TextStyle(fontSize: 11)), Text(money(first.targetAmount), style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: AppTheme.textSlate500))]),
            const SizedBox(height: 8),
            ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: pct/100, minHeight: 8, backgroundColor: const Color(0xFFF1F5F9), valueColor: const AlwaysStoppedAnimation(AppTheme.royalBlue))),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: ()=> showPlanModal(context, ref, mode: PlanModalMode.deposit, plan: first), style: FilledButton.styleFrom(backgroundColor: AppTheme.royalBlueSoftBg, foregroundColor: AppTheme.royalBlue, side: const BorderSide(color: AppTheme.royalBlueSoftBorder), padding: const EdgeInsets.symmetric(vertical: 10)), child: const Text('Setor Dana', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)))),
          ]),
        );
      },
      orElse: ()=> const SizedBox.shrink(),
    );
  }
}

class _HistoryCollapsible extends ConsumerWidget {
  const _HistoryCollapsible({required this.visible, required this.expanded, required this.onToggle, required this.txsAsync});
  final bool visible; final bool expanded; final VoidCallback onToggle; final AsyncValue<List<Transaction>> txsAsync;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppTheme.borderSlate)),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(width: 32, height: 32, decoration: BoxDecoration(color: AppTheme.royalBlueSoftBg, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppTheme.royalBlueSoftBorder)), child: const Icon(Icons.history, size: 16, color: AppTheme.royalBlue)),
            const SizedBox(width: 10),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Riwayat Transaksi Terkini', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)), Text('mutasi tercatat dalam database', style: TextStyle(fontSize: 10, color: AppTheme.textSlate500))])),
            FilledButton(
              onPressed: onToggle,
              style: FilledButton.styleFrom(backgroundColor: expanded? const Color(0xFFF1F5F9): AppTheme.royalBlue, foregroundColor: expanded? AppTheme.textSlate500: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Text(expanded? 'Tutup Riwayat':'Buka Riwayat', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)), Icon(expanded? Icons.keyboard_arrow_up: Icons.keyboard_arrow_down, size: 14)]),
            ),
          ]),
        ),
        if (!expanded)
          Padding(
            padding: const EdgeInsets.fromLTRB(14,0,14,14),
            child: InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: AppTheme.bgSlate, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.borderSlate, style: BorderStyle.solid)),
                child: Row(children: [Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppTheme.royalBlue, shape: BoxShape.circle)), const SizedBox(width: 8), Expanded(child: txsAsync.maybeWhen(data: (l)=> Text('Tampilan minimalis aktif • Tap untuk menampilkan ${l.take(6).length} mutasi', style: const TextStyle(fontSize: 11, color: AppTheme.textSlate500)), orElse: ()=> const Text('Tampilan minimalis aktif', style: TextStyle(fontSize: 11)))), const Icon(Icons.chevron_right, size: 14, color: AppTheme.textSlate500)]),
              ),
            ),
          ),
        if (expanded)
          txsAsync.when(
            data: (txs){
              final list = txs.take(6).toList();
              if (list.isEmpty) return const Padding(padding: EdgeInsets.all(20), child: Text('Belum ada transaksi', style: TextStyle(fontSize: 12, color: AppTheme.textSlate500)));
              return Column(children: [
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: list.map((tx){
                    final isIncome = tx.type==TransactionTypes.income;
                    final isTransfer = tx.type==TransactionTypes.transfer;
                    return InkWell(
                      onTap: ()=> showTransactionDetailModal(context, ref, tx),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: AppTheme.bgSlate, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE2E8F0))),
                        child: Row(children: [
                          Container(width: 32, height: 32, decoration: BoxDecoration(color: isIncome? AppTheme.emeraldBg: isTransfer? AppTheme.royalBlueSoftBg: AppTheme.roseBg, borderRadius: BorderRadius.circular(8), border: Border.all(color: isIncome? const Color(0xFFA7F3D0): isTransfer? AppTheme.royalBlueSoftBorder: const Color(0xFFFECDD3))), child: Icon(isIncome? Icons.arrow_downward: isTransfer? Icons.swap_horiz: Icons.arrow_upward, size: 14, color: isIncome? AppTheme.emerald: isTransfer? AppTheme.royalBlue: AppTheme.rose)),
                          const SizedBox(width: 10),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(tx.note.isEmpty? (isTransfer? 'Transfer Antar Akun': tx.type) : tx.note, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
                            Text('${tx.type} • ${date_util.formatDate(tx.date)}', style: const TextStyle(fontSize: 10, color: AppTheme.textSlate500), overflow: TextOverflow.ellipsis),
                          ])),
                          const SizedBox(width: 8),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text(visible? '${isIncome? '+': isTransfer? '': '-'}${formatCurrency(tx.amount)}' : '••••', style: TextStyle(fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w800, color: isIncome? AppTheme.emerald: isTransfer? AppTheme.royalBlue: AppTheme.rose)),
                            const SizedBox(height: 4),
                            InkWell(onTap: ()=> showDeleteVerificationModal(context, ref, tx), borderRadius: BorderRadius.circular(8), child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppTheme.borderSlate)), child: const Icon(Icons.close, size: 10, color: AppTheme.textSlate500))),
                          ]),
                        ]),
                      ),
                    );
                  }).toList()),
                ),
                Padding(padding: const EdgeInsets.only(bottom: 12), child: TextButton(onPressed: ()=> context.go('/reports'), child: const Row(mainAxisSize: MainAxisSize.min, children: [Text('Buka Filter & Laporan Bulanan Lengkap', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)), Icon(Icons.chevron_right, size: 14)]))),
              ]);
            },
            loading: ()=> const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()),
            error: (e,_)=> Padding(padding: const EdgeInsets.all(16), child: Text('Error $e')),
          ),
      ]),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, Transaction tx) async {
    final db = ref.read(databaseProvider);
    final calc = ref.read(balanceCalculatorProvider);
    final acc = await db.getAccountById(tx.accountId);
    final oldBal = acc!=null ? await calc.calculateAccountBalance(acc.id) : 0.0;
    double newBal = oldBal;
    if (tx.type==TransactionTypes.income) newBal -= tx.amount;
    if (tx.type==TransactionTypes.expense) newBal += tx.amount;
    if (tx.type==TransactionTypes.transfer) newBal += tx.amount + tx.feeAmount;
    final step1 = await showDialog<bool>(context: context, builder: (ctx)=> AlertDialog(title: const Row(children: [Icon(Icons.warning_amber_rounded, color: AppTheme.amber), SizedBox(width: 8), Text('Hapus Transaksi?')]), content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Transaksi: ${tx.note.isEmpty? tx.type: tx.note}', style: const TextStyle(fontWeight: FontWeight.w700)), const SizedBox(height: 8), Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: AppTheme.bgSlate, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.borderSlate)), child: Column(children: [Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Saldo sebelum', style: TextStyle(fontSize: 12)), Text(formatCurrency(oldBal), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700))]), const SizedBox(height: 4), Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Saldo sesudah', style: TextStyle(fontSize: 12)), Text(formatCurrency(newBal), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, color: AppTheme.royalBlue))]), if(tx.planId!=null) const Padding(padding: EdgeInsets.only(top: 6), child: Text('⚠️ Dana rencana terkait akan dikembalikan', style: TextStyle(fontSize: 11, color: AppTheme.amberText))) ]))]), actions: [TextButton(onPressed: ()=> Navigator.pop(ctx,false), child: const Text('Batal')), FilledButton(onPressed: ()=> Navigator.pop(ctx,true), style: FilledButton.styleFrom(backgroundColor: AppTheme.rose), child: const Text('Lanjut'))]));
    if (step1!=true || !context.mounted) return;
    final hasPin = await ref.read(securityServiceProvider).isPinSet();
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx)=> AlertDialog(title: const Text('Verifikasi Keamanan'), content: Column(mainAxisSize: MainAxisSize.min, children: [Text(hasPin? 'Masukkan PIN 4 digit':'Ketik HAPUS untuk konfirmasi'), const SizedBox(height: 12), TextField(controller: ctrl, obscureText: hasPin, maxLength: hasPin?4:5, decoration: InputDecoration(labelText: hasPin? 'PIN':'Ketik HAPUS'))]), actions: [TextButton(onPressed: ()=> Navigator.pop(ctx,false), child: const Text('Batal')), FilledButton(onPressed: ()=> Navigator.pop(ctx,true), style: FilledButton.styleFrom(backgroundColor: AppTheme.rose), child: const Text('Hapus Permanen'))]));
    if (ok!=true || !context.mounted) return;
    bool verified=false;
    if (hasPin){ verified = await ref.read(securityServiceProvider).verifyPin(ctrl.text); if(!verified && context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('PIN salah'))); } else { verified = ctrl.text.trim().toUpperCase()=='HAPUS'; if(!verified && context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ketik HAPUS dengan benar'))); }
    if(!verified) return;
    await db.deleteTransaction(tx.id);
    invalidateFinancialData(ref);
    if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Transaksi dihapus')));
  }
}

class _ActionGrid extends ConsumerWidget {
  const _ActionGrid();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(children: [
      Expanded(child: _ActionTile(label: 'Keluar', icon: Icons.arrow_upward_rounded, bg: const Color(0xFFFFF1F2), border: const Color(0xFFFECDD3), iconColor: AppTheme.rose, onTap: () => showTransactionModal(context, ref, initialType: TransactionTypes.expense))),
      const SizedBox(width: 10),
      Expanded(child: _ActionTile(label: 'Masuk', icon: Icons.arrow_downward_rounded, bg: AppTheme.emeraldBg, border: const Color(0xFFA7F3D0), iconColor: AppTheme.emerald, onTap: () => showTransactionModal(context, ref, initialType: TransactionTypes.income))),
      const SizedBox(width: 10),
      Expanded(child: _ActionTile(label: 'Transfer', icon: Icons.swap_horiz_rounded, bg: AppTheme.royalBlueSoftBg, border: AppTheme.royalBlueSoftBorder, iconColor: AppTheme.royalBlue, onTap: () => showTransactionModal(context, ref, initialType: TransactionTypes.transfer))),
      const SizedBox(width: 10),
      Expanded(child: _ActionTile(label: 'Rencana', icon: Icons.flag_outlined, bg: const Color(0xFFEEF2FF), border: const Color(0xFFC7D2FE), iconColor: const Color(0xFF4F46E5), onTap: () => context.push('/plans/new'))),
    ]);
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.label, required this.icon, required this.bg, required this.border, required this.iconColor, required this.onTap});
  final String label; final IconData icon; final Color bg; final Color border; final Color iconColor; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.borderSlate), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 2))]),
        child: Column(children: [
          Container(width: 44, height: 44, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: border)), child: Icon(icon, size: 22, color: iconColor)),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textSlate900)),
        ]),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.msg}); final String msg;
  @override
  Widget build(BuildContext context)=> Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: AppTheme.roseBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppTheme.rose)), child: Text(msg, style: const TextStyle(color: AppTheme.roseText)));
}
