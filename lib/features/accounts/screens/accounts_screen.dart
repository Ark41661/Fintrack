import 'package:drift/drift.dart' hide Column;
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:fintrack/features/accounts/widgets/account_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

double _parseCurrency(String text) {
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return 0;
  return double.tryParse(digits) ?? 0;
}

const _accountColors = [
  0xFF2196F3, // blue
  0xFF4CAF50, // green
  0xFFFF9800, // orange
  0xFFE91E63, // pink
  0xFF9C27B0, // purple
  0xFF009688, // teal
  0xFF795548, // brown
  0xFF607D8B, // blue-grey
];

class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(allAccountsProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF8FAFC),
        title: const Text('Rekening & Dompet', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => showAccountModal(context, ref),
          ),
        ],
      ),
      body: accountsAsync.when(
        data: (accounts) {
          if (accounts.isEmpty) {
            return EmptyState(
              message: 'Belum ada rekening. Tambahkan rekening pertama Anda.',
              action: FilledButton(
                onPressed: () => showAccountModal(context, ref),
                child: const Text('Tambah Rekening'),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: accounts.length,
            itemBuilder: (context, index) {
              final account = accounts[index];
              return _AccountCard(account: account);
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}

class _AccountCard extends ConsumerWidget {
  const _AccountCard({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<double>(
      future: ref.read(balanceCalculatorProvider).calculateAccountBalance(account.id),
      builder: (context, snapshot) {
        final balance = snapshot.data ?? 0;
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Color(account.color).withValues(alpha: 0.2),
              child: Icon(Icons.account_balance, color: Color(account.color)),
            ),
            title: Text(account.name),
            subtitle: Text(
              '${AccountTypes.label(account.type)}${account.isActive ? '' : ' (Diarsipkan)'}',
            ),
            trailing: Text(
              formatCurrency(balance),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            onTap: () => context.push('/accounts/${account.id}'),
          ),
        );
      },
    );
  }
}

class AccountFormScreen extends ConsumerStatefulWidget {
  const AccountFormScreen({super.key, this.accountId});

  final String? accountId;

  @override
  ConsumerState<AccountFormScreen> createState() => _AccountFormScreenState();
}

class _AccountFormScreenState extends ConsumerState<AccountFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _balanceController = TextEditingController();
  final _numberController = TextEditingController();
  String _type = AccountTypes.bank;
  int _color = 0xFF2196F3;
  bool _loading = false;
  DateTime? _originalCreatedAt;

  @override
  void initState() {
    super.initState();
    if (widget.accountId != null) _loadAccount();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _balanceController.dispose();
    _numberController.dispose();
    super.dispose();
  }

  Future<void> _loadAccount() async {
    final account = await ref.read(databaseProvider).getAccountById(widget.accountId!);
    if (account != null && mounted) {
      _nameController.text = account.name;
      _balanceController.text = account.initialBalance.toStringAsFixed(0);
      _numberController.text = account.accountNumber ?? '';
      setState(() {
        _type = account.type;
        _color = account.color;
        _originalCreatedAt = account.createdAt;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    // trim name
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama rekening wajib diisi')),
      );
      return;
    }
    setState(() => _loading = true);

    try {
      final db = ref.read(databaseProvider);
      final id = widget.accountId ?? const Uuid().v4();
      final balance = _parseCurrency(_balanceController.text);
      final companion = AccountsCompanion(
        id: Value(id),
        name: Value(name),
        type: Value(_type),
        initialBalance: Value(balance),
        color: Value(_color),
        accountNumber: Value(
            _numberController.text.trim().isEmpty ? null : _numberController.text.trim()),
        isActive: const Value(true),
        createdAt: Value(_originalCreatedAt ?? DateTime.now()),
      );

      if (widget.accountId != null) {
        await db.updateAccount(companion);
      } else {
        await db.insertAccount(companion);
      }

      invalidateFinancialData(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(widget.accountId != null
                  ? 'Rekening diperbarui'
                  : 'Rekening "$name" berhasil dibuat')),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.accountId != null ? 'Edit Rekening' : 'Tambah Rekening'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Nama Rekening *',
                hintText: 'Contoh: BCA Utama, Dompet Tunai, GoPay',
                prefixIcon: Icon(Icons.account_balance_wallet),
              ),
              textCapitalization: TextCapitalization.words,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'Nama rekening wajib diisi';
                if (v.trim().length < 2) return 'Minimal 2 karakter';
                return null;
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _type,
              decoration: const InputDecoration(
                labelText: 'Tipe Rekening',
                prefixIcon: Icon(Icons.category),
              ),
              items: AccountTypes.all
                  .map((t) => DropdownMenuItem(value: t, child: Text(AccountTypes.label(t))))
                  .toList(),
              onChanged: (v) => setState(() => _type = v!),
            ),
            const SizedBox(height: 16),
            // PRD: Saldo Awal sebagai initialBalance - gunakan AmountInput agar parsing Rp 1.000.000 benar
            AmountInput(
              controller: _balanceController,
              label: 'Saldo Awal',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _numberController,
              decoration: const InputDecoration(
                labelText: 'No. Rekening / Akun (opsional)',
                hintText: 'Contoh: 1234567890',
                prefixIcon: Icon(Icons.numbers),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Warna Identitas',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _accountColors.map((c) {
                final selected = c == _color;
                return GestureDetector(
                  onTap: () => setState(() => _color = c),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: selected
                          ? Border.all(color: Colors.black, width: 3)
                          : null,
                    ),
                    child: selected ? const Icon(Icons.check, color: Colors.white, size: 20) : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _loading ? null : _save,
              icon: _loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save),
              label: Text(widget.accountId != null ? 'Update Rekening' : 'Simpan Rekening'),
            ),
            const SizedBox(height: 8),
            Text(
              'Saldo selanjutnya dihitung otomatis dari mutasi (Pemasukan - Pengeluaran ± Transfer). Gunakan Koreksi Saldo di detail rekening jika ada selisih fisik.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }
}
