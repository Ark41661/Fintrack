import 'package:drift/drift.dart' show Value;
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/models/enums.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/utils/currency_formatter.dart';
import 'package:fintrack/core/widgets/amount_input.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:uuid/uuid.dart';

Future<void> showAccountModal(
  BuildContext context,
  WidgetRef ref, {
  String? accountId,
}) {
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
  final _balanceCtrl = TextEditingController();
  String _type = AccountTypes.bank;
  int _colorInt = kAccentColorPalette.first;
  bool _loading = false;
  DateTime? _origCreated;

  double get _balance => evaluateAmountExpression(_balanceCtrl.text);

  @override
  void initState() {
    super.initState();
    if (widget.accountId != null) _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _numberCtrl.dispose();
    _balanceCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final acc = await ref.read(databaseProvider).getAccountById(widget.accountId!);
    if (acc != null && mounted) {
      _nameCtrl.text = acc.name;
      _numberCtrl.text = acc.accountNumber ?? '';
      _balanceCtrl.text = formatRupiahNoSymbol(acc.initialBalance);
      setState(() {
        _type = acc.type;
        _colorInt = acc.color;
        _origCreated = acc.createdAt;
      });
    }
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mohon masukkan nama dompet.')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final db = ref.read(databaseProvider);
      final id = widget.accountId ?? const Uuid().v4();
      final comp = AccountsCompanion(
        id: Value(id),
        name: Value(name),
        type: Value(_type),
        initialBalance: Value(_balance),
        color: Value(_colorInt),
        accountNumber: Value(
          _numberCtrl.text.trim().isEmpty ? null : _numberCtrl.text.trim(),
        ),
        isActive: const Value(true),
        createdAt: Value(_origCreated ?? DateTime.now()),
      );
      if (widget.accountId != null) {
        await db.updateAccount(comp);
      } else {
        await db.insertAccount(comp);
      }
      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.accountId != null
                ? 'Dompet diperbarui'
                : 'Dompet "$name" disimpan'),
            backgroundColor: AppTheme.emerald,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.accountId != null;
    final surface = AppTheme.surfaceCard(context);
    final secondary = AppTheme.secondaryText(context);

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.90),
      child: Column(
        children: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: secondary.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Color(_colorInt).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(LucideIcons.wallet, size: 17, color: Color(_colorInt)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isEdit ? 'Edit Dompet' : 'Tambah Dompet Baru',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(LucideIcons.x, size: 19),
                  tooltip: 'Tutup',
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 14,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              children: [
                const Text('Tipe Dompet',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                GridView.count(
                  crossAxisCount: 5,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 6,
                  childAspectRatio: 0.9,
                  children: [
                    _TypeBtn(
                      label: 'Bank',
                      icon: LucideIcons.landmark,
                      color: Color(_colorInt),
                      selected: _type == AccountTypes.bank,
                      onTap: () => setState(() => _type = AccountTypes.bank),
                    ),
                    _TypeBtn(
                      label: 'E-Wallet',
                      icon: LucideIcons.smartphone,
                      color: Color(_colorInt),
                      selected: _type == AccountTypes.ewallet,
                      onTap: () => setState(() => _type = AccountTypes.ewallet),
                    ),
                    _TypeBtn(
                      label: 'Tunai',
                      icon: LucideIcons.banknote,
                      color: Color(_colorInt),
                      selected: _type == AccountTypes.cash,
                      onTap: () => setState(() => _type = AccountTypes.cash),
                    ),
                    _TypeBtn(
                      label: 'Invest',
                      icon: LucideIcons.trendingUp,
                      color: Color(_colorInt),
                      selected: _type == AccountTypes.investment,
                      onTap: () => setState(() => _type = AccountTypes.investment),
                    ),
                    _TypeBtn(
                      label: 'Lainnya',
                      icon: LucideIcons.ellipsis,
                      color: Color(_colorInt),
                      selected: _type == AccountTypes.other,
                      onTap: () => setState(() => _type = AccountTypes.other),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nama Dompet / Bank *',
                    hintText: 'Contoh: BCA Payroll, GoPay Utama, Tunai...',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _numberCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nomor Rekening / HP (Opsional)',
                    hintText: 'Contoh: 8820 491 201 atau 0812-xxxx',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _balanceCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsFormatter()],
                  style: AppTheme.moneyStyle(context, fontSize: 16, fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(
                    labelText: 'Saldo Awal (Rp)',
                    hintText: '0',
                    prefixText: 'Rp ',
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Warna Kartu',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: kAccentColorPalette.map((c) {
                    final sel = c == _colorInt;
                    return GestureDetector(
                      onTap: () => setState(() => _colorInt = c),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: sel ? Border.all(color: Colors.white, width: 2.5) : null,
                          boxShadow: sel
                              ? [BoxShadow(color: Color(c).withValues(alpha: 0.45), blurRadius: 8)]
                              : null,
                        ),
                        child: sel
                            ? const Icon(LucideIcons.check, size: 15, color: Colors.white)
                            : null,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _save,
                    icon: _loading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(LucideIcons.check, size: 17),
                    label: Text(isEdit ? 'Perbarui Dompet' : 'Simpan Dompet'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TypeBtn extends StatelessWidget {
  const _TypeBtn({
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.secondaryText(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: selected ? color : AppTheme.subtleFill(context),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: selected ? Colors.white : secondary),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : secondary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
