import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:fintrack/core/domain/services/habit_service.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:fintrack/core/widgets/summary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _nameCtrl = TextEditingController();
  final _taglineCtrl = TextEditingController();
  int _avatarColor = 0xFF059669;
  int _payday = 25;
  int _savingsTarget = 20;
  String? _avatarEmoji;
  String? _photoPath;
  bool _loaded = false;
  bool _saving = false;

  static const _profileEmojis = [
    '💼',
    '🚀',
    '💎',
    '🦊',
    '🦁',
    '⚡',
    '🌱',
    '🎯',
    '🧠',
    '🛡️',
    '😎',
    '🌟',
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _taglineCtrl.dispose();
    super.dispose();
  }

  void _syncFromProfile(UserProfileData p) {
    if (_loaded) return;
    _loaded = true;
    _nameCtrl.text = p.name;
    _taglineCtrl.text = p.tagline;
    _avatarColor = p.avatarColorHex;
    _payday = p.paydayOfMonth;
    _savingsTarget = p.savingsTargetPct;
    _avatarEmoji = p.avatarEmoji;
    _photoPath = p.photoPath;
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'F';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  Future<void> _pickPhoto() async {
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.image);
      final srcPath = res?.files.single.path;
      if (srcPath == null) return;
      final dir = await getApplicationDocumentsDirectory();
      final ext = srcPath.split('.').last;
      final dest = File('${dir.path}/fintrack_avatar.$ext');
      await File(srcPath).copy(dest.path);
      if (mounted) {
        setState(() {
          _photoPath = dest.path;
          _avatarEmoji = null;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memilih foto: $e')),
        );
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(habitServiceProvider).saveUserProfile(UserProfileData(
            name: _nameCtrl.text.trim(),
            tagline: _taglineCtrl.text.trim(),
            avatarColorHex: _avatarColor,
            paydayOfMonth: _payday,
            savingsTargetPct: _savingsTarget,
            avatarEmoji: _avatarEmoji,
            photoPath: _photoPath,
          ));
      HapticFeedback.mediumImpact();
      invalidateFinancialData(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profil berhasil disimpan'),
            backgroundColor: AppTheme.emerald,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(userProfileProvider);
    final habit = ref.watch(habitStatusProvider).valueOrNull;
    final accountsCount = (ref.watch(accountsProvider).valueOrNull ?? []).length;
    final secondary = AppTheme.secondaryText(context);

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(title: const Text('Profil & Preferensi')),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (profile) {
          _syncFromProfile(profile);
          final hasPhoto = _photoPath != null && File(_photoPath!).existsSync();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
            children: [
              // Avatar Hero Card
              ObsidianCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    GestureDetector(
                      onTap: _pickPhoto,
                      child: Stack(
                        children: [
                          Container(
                            width: 84,
                            height: 84,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Color(_avatarColor),
                              shape: BoxShape.circle,
                              image: hasPhoto
                                  ? DecorationImage(
                                      image: FileImage(File(_photoPath!)),
                                      fit: BoxFit.cover,
                                    )
                                  : null,
                            ),
                            child: hasPhoto
                                ? null
                                : (_avatarEmoji != null
                                    ? Text(_avatarEmoji!, style: const TextStyle(fontSize: 36))
                                    : Text(
                                        _initials(_nameCtrl.text.isEmpty ? profile.name : _nameCtrl.text),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 28,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      )),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: AppTheme.obsidian,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                              child: const Icon(LucideIcons.pencil, size: 13, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _pickPhoto,
                          icon: const Icon(LucideIcons.upload, size: 14),
                          label: const Text('Pilih Foto', style: TextStyle(fontSize: 12)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            minimumSize: Size.zero,
                          ),
                        ),
                        if (hasPhoto || _avatarEmoji != null)
                          TextButton(
                            onPressed: () => setState(() {
                              _photoPath = null;
                              _avatarEmoji = null;
                            }),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              minimumSize: Size.zero,
                            ),
                            child: const Text('Pakai Inisial', style: TextStyle(fontSize: 12)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // Journey Stats Strip
                    Row(
                      children: [
                        _StatPill(
                          icon: LucideIcons.flame,
                          color: AppTheme.amber,
                          value: '${habit?.currentStreak ?? 0} hr',
                          label: 'Streak Catat',
                        ),
                        const SizedBox(width: 8),
                        _StatPill(
                          icon: LucideIcons.receiptText,
                          color: AppTheme.emerald,
                          value: '${habit?.totalTransactions ?? 0}',
                          label: 'Transaksi',
                        ),
                        const SizedBox(width: 8),
                        _StatPill(
                          icon: LucideIcons.wallet,
                          color: AppTheme.sky,
                          value: '$accountsCount',
                          label: 'Dompet',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Identity & Goals Card
              ObsidianCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Identitas & Target Finansial',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _nameCtrl,
                      onChanged: (_) => setState(() {}),
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nama Panggilan',
                        prefixIcon: Icon(LucideIcons.user, size: 17),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _taglineCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Motto / Target Finansial (Opsional)',
                        hintText: 'Contoh: Bebas finansial & dana darurat 6 bulan',
                        prefixIcon: Icon(LucideIcons.target, size: 17),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Warna Avatar',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: kAccentColorPalette.map((c) {
                        final sel = c == _avatarColor;
                        return GestureDetector(
                          onTap: () => setState(() => _avatarColor = c),
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: Color(c),
                              shape: BoxShape.circle,
                              border: sel ? Border.all(color: Colors.white, width: 2.5) : null,
                            ),
                            child: sel
                                ? const Icon(LucideIcons.check, size: 14, color: Colors.white)
                                : null,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    const Text('Atau Pilih Emoji Avatar',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _profileEmojis.map((em) {
                        final sel = _avatarEmoji == em && !hasPhoto;
                        return InkWell(
                          onTap: () => setState(() {
                            _avatarEmoji = em;
                            _photoPath = null;
                          }),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 38,
                            height: 38,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: sel
                                  ? Color(_avatarColor).withValues(alpha: 0.22)
                                  : AppTheme.subtleFill(context),
                              borderRadius: BorderRadius.circular(10),
                              border: sel ? Border.all(color: Color(_avatarColor), width: 1.5) : null,
                            ),
                            child: Text(em, style: const TextStyle(fontSize: 18)),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Financial Cycle Preferences
              ObsidianCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Siklus Keuangan Pribadi',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Tanggal Gajian Bulanan',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                            Text(
                              'Patokan pengingat Bagi Gaji',
                              style: TextStyle(fontSize: 11, color: secondary),
                            ),
                          ],
                        ),
                        DropdownButton<int>(
                          value: _payday,
                          items: List.generate(
                            28,
                            (i) => DropdownMenuItem(
                              value: i + 1,
                              child: Text('Tgl ${i + 1}',
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                          ),
                          onChanged: (v) {
                            if (v != null) setState(() => _payday = v);
                          },
                        ),
                      ],
                    ),
                    const Divider(),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Target Savings Rate',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        Text(
                          '$_savingsTarget%',
                          style: AppTheme.moneyStyle(
                            context,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.emerald,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: _savingsTarget.toDouble(),
                      min: 5,
                      max: 70,
                      divisions: 13,
                      activeColor: AppTheme.emerald,
                      onChanged: (v) => setState(() => _savingsTarget = v.round()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(LucideIcons.check, size: 17),
                  label: const Text('Simpan Profil'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: AppTheme.subtleFill(context),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(height: 4),
            Text(
              value,
              style: AppTheme.moneyStyle(context, fontSize: 14, fontWeight: FontWeight.w800),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 10, color: AppTheme.secondaryText(context)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
