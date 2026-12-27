import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/services/debt_service.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/app_alert.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class _SplitFriendRow {
  _SplitFriendRow({String name = ''})
      : nameCtrl = TextEditingController(text: name),
        amountCtrl = TextEditingController();

  final TextEditingController nameCtrl;
  final TextEditingController amountCtrl;

  void dispose() {
    nameCtrl.dispose();
    amountCtrl.dispose();
  }
}

/// Patungan / Split Bill -> Bagian Saya dicatat Pengeluaran, Bagian Teman otomatis jadi Piutang!
class SplitBillScreen extends ConsumerStatefulWidget {
  const SplitBillScreen({super.key});

  @override
  ConsumerState<SplitBillScreen> createState() => _SplitBillScreenState();
}

class _SplitBillScreenState extends ConsumerState<SplitBillScreen> {
  final _titleCtrl = TextEditingController();
  final _totalCtrl = TextEditingController();
  final _myCustomCtrl = TextEditingController();
  final List<_SplitFriendRow> _friends = [
    _SplitFriendRow(name: 'Teman 1'),
  ];

  bool _equalSplit = true;
  bool _deductFriendsFromWallet = true;
  String? _accountId;
  String? _categoryId;
  bool _saving = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _totalCtrl.dispose();
    _myCustomCtrl.dispose();
    for (final f in _friends) {
      f.dispose();
    }
    super.dispose();
  }

  double get _totalBill => evaluateAmountExpression(_totalCtrl.text);

  double get _equalShare {
    final totalPeople = 1 + _friends.length;
    if (totalPeople <= 0 || _totalBill <= 0) return 0;
    return (_totalBill / totalPeople).roundToDouble();
  }

  double get _myShare =>
      _equalSplit ? _equalShare : evaluateAmountExpression(_myCustomCtrl.text);

  double _friendShare(_SplitFriendRow f) =>
      _equalSplit ? _equalShare : evaluateAmountExpression(f.amountCtrl.text);

  double get _sumAllocated {
    double sum = _myShare;
    for (final f in _friends) {
      sum += _friendShare(f);
    }
    return sum;
  }

  void _addFriend() {
    HapticFeedback.selectionClick();
    setState(() {
      _friends.add(_SplitFriendRow(name: 'Teman ${_friends.length + 1}'));
    });
  }

  void _removeFriend(int idx) {
    if (_friends.length <= 1) return;
    HapticFeedback.selectionClick();
    setState(() {
      final removed = _friends.removeAt(idx);
      removed.dispose();
    });
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      await showErrorAlert(
        context,
        title: 'Judul Wajib',
        message: 'Masukkan nama acara/tagihan (contoh: Makan Malam Bareng).',
      );
      return;
    }
    if (_totalBill <= 0) {
      await showErrorAlert(
        context,
        title: 'Total Tagihan Wajib',
        message: 'Masukkan total nominal struk lebih dari Rp 0.',
      );
      return;
    }
    if (_accountId == null) {
      await showErrorAlert(
        context,
        title: 'Dompet Belum Dipilih',
        message: 'Pilih dompet yang digunakan untuk membayar tagihan.',
      );
      return;
    }
    if (_categoryId == null) {
      await showErrorAlert(
        context,
        title: 'Kategori Wajib',
        message: 'Pilih kategori untuk porsi pengeluaran Anda.',
      );
      return;
    }

    for (final f in _friends) {
      if (f.nameCtrl.text.trim().isEmpty) {
        await showErrorAlert(
          context,
          title: 'Nama Teman Kosong',
          message: 'Mohon isi semua nama peserta patungan.',
        );
        return;
      }
      if (_friendShare(f) <= 0) {
        await showErrorAlert(
          context,
          title: 'Nominal Teman Kosong',
          message: 'Nominal porsi "${f.nameCtrl.text.trim()}" harus lebih dari Rp 0.',
        );
        return;
      }
    }

    if (!_equalSplit && (_sumAllocated - _totalBill).abs() > 100) {
      final proceed = await showConfirmAlert(
        context,
        title: 'Selisih Total Pembagian',
        message:
            'Jumlah rincian (${formatCurrency(_sumAllocated)}) berbeda dengan total struk (${formatCurrency(_totalBill)}). Tetap simpan sesuai rincian?',
        confirmText: 'Tetap Simpan',
        confirmColor: AppTheme.amber,
      );
      if (!proceed) return;
    }

    setState(() => _saving = true);
    try {
      final txSvc = ref.read(transactionServiceProvider);
      final debtSvc = ref.read(debtServiceProvider);

      // 1. Catat porsi "Saya" sebagai pengeluaran nyata
      if (_myShare > 0) {
        await txSvc.addExpense(
          accountId: _accountId!,
          amount: _myShare,
          categoryId: _categoryId!,
          date: DateTime.now(),
          note: 'Patungan: $title',
        );
      }

      // 2. Catat porsi masing-masing teman sebagai Piutang (dan potong saldo jika diaktifkan)
      for (final f in _friends) {
        await debtSvc.addDebt(
          personName: f.nameCtrl.text.trim(),
          type: DebtTypes.receivable,
          totalAmount: _friendShare(f),
          note: 'Patungan: $title',
          accountId: _accountId,
          recordInitialTransaction: _deductFriendsFromWallet,
        );
      }

      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Patungan tersimpan! ${_friends.length} piutang otomatis dibuat.',
            ),
            backgroundColor: AppTheme.emerald,
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        await showErrorAlert(
          context,
          title: 'Gagal Menyimpan Patungan',
          message: e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).valueOrNull ?? <Account>[];
    final balancesMap = ref.watch(accountBalancesProvider).valueOrNull ?? {};
    final expCats = ref.watch(expenseCategoriesProvider).valueOrNull ?? <Category>[];
    final secondary = AppTheme.secondaryText(context);

    if (accounts.isNotEmpty &&
        (_accountId == null || !accounts.any((a) => a.id == _accountId))) {
      _accountId = accounts.first.id;
    }
    if (expCats.isNotEmpty &&
        (_categoryId == null || !expCats.any((c) => c.id == _categoryId))) {
      _categoryId = expCats
              .where((c) => c.name.toLowerCase().contains('makan'))
              .firstOrNull
              ?.id ??
          expCats.first.id;
    }

    final totalPeople = 1 + _friends.length;

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(title: const Text('Patungan (Split Bill)')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          ObsidianCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _titleCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nama Acara / Tagihan *',
                    hintText: 'Contoh: Makan Malam, Karaoke, Villa #liburan',
                    prefixIcon: Icon(LucideIcons.receiptText, size: 17),
                  ),
                ),
                const SizedBox(height: 14),
                Center(
                  child: Text(
                    'Total Nominal Struk (Rp)',
                    style: TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700, color: secondary),
                  ),
                ),
                const SizedBox(height: 4),
                BigAmountField(
                  controller: _totalCtrl,
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Pembayar & Kategori
          const Text('Dibayar Pakai Dompet',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (accounts.isEmpty)
            ObsidianCard(
              padding: const EdgeInsets.all(14),
              child: Text('Buat dompet terlebih dahulu.',
                  style: TextStyle(color: secondary)),
            )
          else
            SizedBox(
              height: 62,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: accounts.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, idx) {
                  final a = accounts[idx];
                  final sel = a.id == _accountId;
                  final col = Color(a.color);
                  final bal = balancesMap[a.id] ?? a.initialBalance;
                  return InkWell(
                    onTap: () => setState(() => _accountId = a.id),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: sel ? col : AppTheme.surfaceCard(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: sel ? col : AppTheme.hairline(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            a.name,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: sel
                                  ? Colors.white
                                  : AppTheme.primaryText(context),
                            ),
                          ),
                          Text(
                            formatCompactCurrency(bal),
                            style: TextStyle(
                              fontSize: 10,
                              color: sel
                                  ? Colors.white.withValues(alpha: 0.85)
                                  : secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 14),
          if (expCats.isNotEmpty)
            DropdownButtonFormField<String>(
              key: ValueKey('split_cat_$_categoryId'),
              initialValue: _categoryId,
              decoration: const InputDecoration(
                labelText: 'Kategori Porsi Saya',
                prefixIcon: Icon(LucideIcons.tag, size: 17),
              ),
              items: expCats
                  .map((c) => DropdownMenuItem(
                        value: c.id,
                        child: Row(
                          children: [
                            CategoryIconView(
                              iconName: c.icon,
                              color: Color(c.color),
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Text(c.name, style: const TextStyle(fontSize: 13)),
                          ],
                        ),
                      ))
                  .toList(),
              onChanged: (v) => setState(() => _categoryId = v),
            ),
          const SizedBox(height: 16),

          // Mode Pembagian
          PillSegmentedBar<bool>(
            items: [
              (value: true, label: 'Bagi Rata ($totalPeople org)'),
              const (value: false, label: 'Nominal Kustom'),
            ],
            selected: _equalSplit,
            onSelect: (v) => setState(() => _equalSplit = v),
          ),
          const SizedBox(height: 14),

          // Daftar Peserta
          ObsidianCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Porsi Saya
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppTheme.emerald.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(LucideIcons.user, size: 16, color: AppTheme.emerald),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Porsi Saya (Pengeluaran)',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                          Text('Tercatat langsung sebagai belanja Anda',
                              style: TextStyle(fontSize: 10.5, color: AppTheme.emerald)),
                        ],
                      ),
                    ),
                    if (_equalSplit)
                      Text(
                        formatCurrency(_myShare),
                        style: AppTheme.moneyStyle(context,
                            fontSize: 13, fontWeight: FontWeight.w800),
                      )
                    else
                      SizedBox(
                        width: 120,
                        child: TextField(
                          controller: _myCustomCtrl,
                          onChanged: (_) => setState(() {}),
                          keyboardType: TextInputType.number,
                          inputFormatters: [ThousandsFormatter()],
                          decoration: const InputDecoration(
                            prefixText: 'Rp ',
                            contentPadding:
                                EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                        ),
                      ),
                  ],
                ),
                const Divider(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Teman Patungan (${_friends.length}) → Otomatis Piutang',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                    TextButton.icon(
                      onPressed: _addFriend,
                      icon: const Icon(LucideIcons.plus, size: 14),
                      label: const Text('Tambah', style: TextStyle(fontSize: 12)),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: Size.zero,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < _friends.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _friends[i].nameCtrl,
                            textCapitalization: TextCapitalization.words,
                            decoration: InputDecoration(
                              hintText: 'Nama teman ${i + 1}',
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (_equalSplit)
                          Text(
                            formatCompactCurrency(_equalShare),
                            style: AppTheme.moneyStyle(
                              context,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.sky,
                            ),
                          )
                        else
                          SizedBox(
                            width: 112,
                            child: TextField(
                              controller: _friends[i].amountCtrl,
                              onChanged: (_) => setState(() {}),
                              keyboardType: TextInputType.number,
                              inputFormatters: [ThousandsFormatter()],
                              decoration: const InputDecoration(
                                prefixText: 'Rp ',
                                contentPadding: EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 10),
                              ),
                            ),
                          ),
                        if (_friends.length > 1)
                          IconButton(
                            onPressed: () => _removeFriend(i),
                            icon: Icon(LucideIcons.x, size: 16, color: secondary),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                  ),
                ],
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Potong saldo dompet untuk talangan teman',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Agar saldo dompet berkurang sesuai total struk penuh yang Anda bayar',
                    style: TextStyle(fontSize: 10.5),
                  ),
                  value: _deductFriendsFromWallet,
                  activeThumbColor: AppTheme.emerald,
                  onChanged: (v) => setState(() => _deductFriendsFromWallet = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(LucideIcons.check, size: 17),
              label: Text(
                'Simpan Patungan (${formatCompactCurrency(_sumAllocated)})',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
