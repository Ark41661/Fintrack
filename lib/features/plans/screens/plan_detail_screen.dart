import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/utils/date_utils.dart' as date_util;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PlanDetailScreen extends ConsumerStatefulWidget {
  const PlanDetailScreen({super.key, required this.planId});

  final String planId;

  @override
  ConsumerState<PlanDetailScreen> createState() => _PlanDetailScreenState();
}

class _PlanDetailScreenState extends ConsumerState<PlanDetailScreen> {
  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: ref.read(databaseProvider).getPlanById(widget.planId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final plan = snapshot.data!;
        final service = ref.read(planServiceProvider);
        final monthly = service.recommendedMonthlySaving(
          plan.targetAmount,
          plan.currentAmount,
          plan.deadline,
        );
        final weekly = service.recommendedWeeklySaving(
          plan.targetAmount,
          plan.currentAmount,
          plan.deadline,
        );

        return Scaffold(
          appBar: AppBar(title: Text(plan.name)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      LinearProgressIndicator(
                        value: plan.targetAmount > 0
                            ? (plan.currentAmount / plan.targetAmount).clamp(0, 1)
                            : 0,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${formatCurrency(plan.currentAmount)} / ${formatCurrency(plan.targetAmount)}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        '${PlanStatus.label(plan.status)} • ${date_util.daysUntil(plan.deadline)} hari lagi',
                      ),
                      if (monthly != null && monthly > 0) ...[
                        const SizedBox(height: 8),
                        Text('Rekomendasi: ${formatCurrency(monthly)}/bulan atau ${formatCurrency(weekly ?? 0)}/minggu'),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _showAllocateDialog(plan),
                      icon: const Icon(Icons.add),
                      label: const Text('Alokasi Dana'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: plan.currentAmount > 0
                          ? () => _showDeallocateDialog(plan)
                          : null,
                      icon: const Icon(Icons.undo),
                      label: const Text('Tarik Alokasi'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text('Sumber Alokasi', style: Theme.of(context).textTheme.titleMedium),
              FutureBuilder(
                future: ref.read(databaseProvider).getPlanSources(plan.id),
                builder: (context, sourcesSnapshot) {
                  final sources = sourcesSnapshot.data ?? [];
                  if (sources.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Belum ada alokasi'),
                    );
                  }
                  return Column(
                    children: sources.map((s) {
                      return FutureBuilder(
                        future: ref.read(databaseProvider).getAccountById(s.accountId),
                        builder: (context, accSnapshot) {
                          return ListTile(
                            title: Text(accSnapshot.data?.name ?? s.accountId),
                            trailing: Text(formatCurrency(s.amount)),
                            subtitle: Text(date_util.formatDate(s.allocatedAt)),
                          );
                        },
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showAllocateDialog(plan) async {
    final amountController = TextEditingController();
    String? accountId;
    final accounts = await ref.read(databaseProvider).getActiveAccounts();

    if (!mounted) return;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Alokasi Dana'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              decoration: const InputDecoration(labelText: 'Rekening Sumber'),
              items: accounts
                  .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                  .toList(),
              onChanged: (v) => accountId = v,
            ),
            TextField(
              controller: amountController,
              decoration: const InputDecoration(
                labelText: 'Nominal',
                prefixText: 'Rp ',
              ),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Alokasi')),
        ],
      ),
    );

    if (result == true && accountId != null) {
      final amount = double.tryParse(amountController.text) ?? 0;
      try {
        await ref.read(planServiceProvider).allocateToPlan(
              planId: widget.planId,
              accountId: accountId!,
              amount: amount,
            );
        invalidateFinancialData(ref);
        setState(() {});
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Dana berhasil dialokasikan')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.toString())),
          );
        }
      }
    }
  }

  Future<void> _showDeallocateDialog(plan) async {
    final amountController = TextEditingController(
      text: plan.currentAmount.toStringAsFixed(0),
    );

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tarik Alokasi / Kembalikan ke Uang Bebas'),
        content: TextField(
          controller: amountController,
          decoration: const InputDecoration(
            labelText: 'Nominal yang ditarik',
            prefixText: 'Rp ',
          ),
          keyboardType: TextInputType.number,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Tarik')),
        ],
      ),
    );

    if (result == true) {
      final amount = double.tryParse(amountController.text) ?? 0;
      try {
        await ref.read(planServiceProvider).deallocateFromPlan(
              planId: widget.planId,
              amount: amount,
            );
        invalidateFinancialData(ref);
        setState(() {});
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Alokasi berhasil ditarik')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.toString())),
          );
        }
      }
    }
  }
}
