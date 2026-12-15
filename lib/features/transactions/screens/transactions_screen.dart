import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:fintrack/features/accounts/widgets/account_modal.dart';
import 'package:fintrack/features/transactions/widgets/transfer_modal.dart';
import 'package:fintrack/features/transactions/widgets/transaction_modal.dart';
import 'package:fintrack/features/transactions/widgets/transaction_detail_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});
  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visible = ref.watch(balanceVisibleProvider);
    final accountsAsync = ref.watch(allAccountsProvider);
    final plansAsync = ref.watch(plansProvider);
    final summaryAsync = ref.watch(financialSummaryProvider);

    final totalAll = summaryAsync.maybeWhen(data: (s) => s.totalBalance, orElse: () => 0.0);
    final totalAllocated = plansAsync.maybeWhen(
      data: (plans) => plans.where((p) => p.status == 'active').fold<double>(0, (a, p) => a + p.currentAmount),
      orElse: () => 0.0,
    );
    final totalAvailable = (totalAll - totalAllocated).clamp(0, double.infinity).toDouble();

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      appBar: AppBar(
        backgroundColor: AppTheme.bgSlate,
        elevation: 0,
        title: const Text('Rekening', style: TextStyle(fontWeight: FontWeight.w800)),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.royalBlue,
          indicatorWeight: 3,
          labelColor: AppTheme.royalBlue,
          unselectedLabelColor: AppTheme.textSlate500,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          tabs: const [
            Tab(text: 'Mutasi'),
            Tab(text: 'Riwayat'),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async => invalidateFinancialData(ref),
        child: TabBarView(
          controller: _tabController,
          children: [
            // Mutasi Tab - Account overview
            _buildMutasiTab(context, ref, visible, accountsAsync, plansAsync, totalAll, totalAllocated, totalAvailable),
            // Riwayat Tab - Transaction history
            _buildRiwayatTab(context, ref, visible),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showTransactionModal(context, ref),
        backgroundColor: AppTheme.royalBlue,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildMutasiTab(BuildContext context, WidgetRef ref, bool visible, AsyncValue<List<Account>> accountsAsync,
      AsyncValue<List<PlanAllocation>> plansAsync, double totalAll, double totalAllocated, double totalAvailable) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        // Header
        Row(children: [
          const Icon(Icons.wallet_outlined, size: 20, color: AppTheme.royalBlue),
          const SizedBox(width: 8),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Dompet & Rekening', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.textSlate900)),
            Text('Kelola rekening bank, e-wallet, kas & investasi', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500)),
          ])),
          FilledButton.icon(
            onPressed: () => showAccountModal(context, ref),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Tambah', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.royalBlue, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          ),
        ]),
        const SizedBox(height: 14),
        // Overview Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10)]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Text('Total di Seluruh Rekening', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500, fontWeight: FontWeight.w600)),
              const Spacer(),
              InkWell(
                onTap: () => showTransferModal(context, ref),
                borderRadius: BorderRadius.circular(12),
                child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: AppTheme.royalBlueSoftBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.royalBlueSoftBorder)), child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.swap_horiz, size: 14, color: AppTheme.royalBlue), SizedBox(width: 4), Text('Transfer Antar Akun', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.royalBlue))])),
              ),
            ]),
            const SizedBox(height: 8),
            Text(visible ? formatCurrency(totalAll) : '••••••••••••', style: const TextStyle(fontFamily: 'monospace', fontSize: 24, fontWeight: FontWeight.w900, color: AppTheme.textSlate900)),
            const SizedBox(height: 12),
            Container(height: 1, color: const Color(0xFFF1F5F9)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppTheme.emeraldBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFA7F3D0))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Bebas Dibelanjakan', style: TextStyle(fontSize: 10, color: Color(0xFF047857), fontWeight: FontWeight.w600)), const SizedBox(height: 2), Text(visible ? formatCurrency(totalAvailable) : '••••', style: const TextStyle(fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF065F46)))]))),
              const SizedBox(width: 10),
              Expanded(child: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppTheme.amberBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFDE68A))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Terkunci di Rencana', style: TextStyle(fontSize: 10, color: Color(0xFF92400E), fontWeight: FontWeight.w600)), const SizedBox(height: 2), Text(visible ? formatCurrency(totalAllocated) : '••••', style: const TextStyle(fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF92400E)))]))),
            ]),
          ]),
        ),
        const SizedBox(height: 14),
        // Accounts List
        accountsAsync.when(
          data: (accounts) {
            final active = accounts.where((a) => a.isActive).toList();
            if (active.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: AppTheme.borderSlate)),
                child: Column(children: [
                  const Icon(Icons.wallet_outlined, size: 32, color: AppTheme.textSlate500),
                  const SizedBox(height: 8),
                  const Text('Belum ada rekening', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  FilledButton.icon(onPressed: () => showAccountModal(context, ref), icon: const Icon(Icons.add), label: const Text('Tambah Rekening')),
                ]),
              );
            }
            return Column(children: active.map((acc) => _AccountCard(account: acc, visible: visible, plansAsync: plansAsync)).toList());
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('Error $e'),
        ),
      ],
    );
  }

  Widget _buildRiwayatTab(BuildContext context, WidgetRef ref, bool visible) {
    final transactionsAsync = ref.watch(transactionsProvider);

    return transactionsAsync.when(
      data: (transactions) {
        if (transactions.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: AppTheme.borderSlate)), child: const Icon(Icons.receipt_long_outlined, size: 40, color: AppTheme.textSlate500)),
                const SizedBox(height: 16),
                const Text('Belum ada transaksi', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 6),
                const Text('Transaksi akan muncul di sini', style: TextStyle(fontSize: 12, color: AppTheme.textSlate500), textAlign: TextAlign.center),
                const SizedBox(height: 20),
                FilledButton.icon(onPressed: () => showTransactionModal(context, ref), icon: const Icon(Icons.add), label: const Text('Tambah Transaksi'), style: FilledButton.styleFrom(backgroundColor: AppTheme.royalBlue)),
              ]),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          itemCount: transactions.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) => _TransactionTile(transaction: transactions[index], visible: visible),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error $e')),
    );
  }
}

class _AccountCard extends ConsumerWidget {
  const _AccountCard({required this.account, required this.visible, required this.plansAsync});
  final Account account;
  final bool visible;
  final AsyncValue<List<PlanAllocation>> plansAsync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<double>(
      future: ref.read(balanceCalculatorProvider).calculateAccountBalance(account.id),
      builder: (context, snap) {
        final bal = snap.data ?? 0;
        return FutureBuilder<List<PlanAllocationSource>>(
          future: ref.read(databaseProvider).getAllPlanSources(),
          builder: (context, srcSnap) {
            double locked = 0;
            if (srcSnap.hasData) {
              for (final s in srcSnap.data!) {
                if (s.accountId == account.id) locked += s.amount;
              }
            }
            final free = (bal - locked).clamp(0, double.infinity).toDouble();
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8)]),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(width: 44, height: 44, decoration: BoxDecoration(color: Color(account.color), borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Color(account.color).withValues(alpha: 0.25), blurRadius: 6)]), child: Icon(switch (account.type) { 'bank' => Icons.account_balance, 'ewallet' => Icons.smartphone, 'cash' => Icons.wallet_outlined, 'investment' => Icons.trending_up, _ => Icons.account_balance } as IconData, color: Colors.white, size: 22)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(account.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)), const SizedBox(height: 2), Text('${switch (account.type) { 'bank' => 'Rekening Bank', 'ewallet' => 'E-Wallet', 'cash' => 'Uang Tunai', 'investment' => 'Investasi / Reksadana', _ => 'Lainnya' }}${account.accountNumber != null && account.accountNumber!.isNotEmpty ? ' • ${account.accountNumber}' : ''}', style: const TextStyle(fontSize: 11, color: AppTheme.textSlate500, fontWeight: FontWeight.w500))])),
                  InkWell(
                    onTap: () => showTransferModal(context, ref, defaultFromId: account.id),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: AppTheme.bgSlate, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.borderSlate)), child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.swap_horiz, size: 12, color: AppTheme.textSlate600), SizedBox(width: 4), Text('Transfer', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.textSlate600))])),
                  ),
                ]),
                const SizedBox(height: 14),
                Container(height: 1, color: const Color(0xFFF1F5F9)),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Total Saldo', style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8), fontWeight: FontWeight.w500)), const SizedBox(height: 2), Text(visible ? formatCurrency(bal) : '••••••••', style: const TextStyle(fontFamily: 'monospace', fontSize: 16, fontWeight: FontWeight.w900, color: AppTheme.textSlate900))])),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [const Text('Bebas Terpakai', style: TextStyle(fontSize: 10, color: Color(0xFF047857), fontWeight: FontWeight.w600)), const SizedBox(height: 2), Text(visible ? formatCurrency(free) : '••••', style: const TextStyle(fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.emerald))])),
                ]),
                if (locked > 0) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: AppTheme.amberBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFDE68A))),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      const Row(children: [Icon(Icons.lock_outline, size: 12, color: Color(0xFFD97706)), SizedBox(width: 6), Text('Terkunci di Rencana:', style: TextStyle(fontSize: 11, color: Color(0xFF92400E), fontWeight: FontWeight.w500))]),
                      Text(visible ? formatCurrency(locked) : '••••', style: const TextStyle(fontFamily: 'monospace', fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF92400E))),
                    ]),
                  ),
                ],
              ]),
            );
          },
        );
      },
    );
  }
}

class _TransactionTile extends ConsumerWidget {
  const _TransactionTile({required this.transaction, required this.visible});
  final Transaction transaction;
  final bool visible;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isIncome = transaction.type == TransactionTypes.income;
    final isExpense = transaction.type == TransactionTypes.expense;
    final isTransfer = transaction.type == TransactionTypes.transfer;
    final isAdjustment = transaction.type == TransactionTypes.adjustment;

    Color typeColor;
    IconData typeIcon;
    String typeLabel;

    if (isIncome) {
      typeColor = AppTheme.emerald;
      typeIcon = Icons.arrow_downward;
      typeLabel = 'Pemasukan';
    } else if (isExpense) {
      typeColor = AppTheme.rose;
      typeIcon = Icons.arrow_upward;
      typeLabel = 'Pengeluaran';
    } else if (isTransfer) {
      typeColor = AppTheme.royalBlue;
      typeIcon = Icons.swap_horiz;
      typeLabel = 'Transfer';
    } else {
      typeColor = const Color(0xFF4F46E5);
      typeIcon = Icons.tune;
      typeLabel = 'Adjustment';
    }

    return InkWell(
      onTap: () => showTransactionDetailModal(context, ref, transaction),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppTheme.borderSlate)),
        child: Row(children: [
          Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: typeColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)), child: Icon(typeIcon, size: 18, color: typeColor)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(typeLabel, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: typeColor)),
              const SizedBox(width: 8),
              Text(date_util.formatDateTime(transaction.date), style: const TextStyle(fontSize: 10, color: AppTheme.textSlate500)),
            ]),
            if (transaction.note.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(transaction.note, style: const TextStyle(fontSize: 11, color: AppTheme.textSlate500), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(
              visible
                  ? (isIncome ? '+${formatCurrency(transaction.amount)}' : '-${formatCurrency(transaction.amount)}')
                  : '••••',
              style: TextStyle(fontFamily: 'monospace', fontSize: 14, fontWeight: FontWeight.w800, color: isIncome ? AppTheme.emerald : (isTransfer ? AppTheme.royalBlue : AppTheme.rose)),
            ),
            if (isTransfer && transaction.feeAmount > 0)
              Text('Fee: ${formatCurrency(transaction.feeAmount)}', style: const TextStyle(fontSize: 9, color: AppTheme.textSlate500)),
          ]),
        ]),
      ),
    );
  }
}