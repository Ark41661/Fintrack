import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:fintrack/core/domain/services/update_check_service.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _pinSet = false;
  bool _biometricEnabled = false;
  bool _canBiometric = false;
  String _name = 'Pengguna';
  String? _savedSuccess;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sec = ref.read(securityServiceProvider);
    final pin = await sec.isPinSet();
    final bioEnabled = await sec.isBiometricEnabled();
    final canBio = await sec.canUseBiometric();
    final name = await ref.read(databaseProvider).getSetting('profile_name');
    if (mounted) {
      setState(() {
        _pinSet = pin;
        _biometricEnabled = bioEnabled;
        _canBiometric = canBio;
        _name = (name == null || name.isEmpty) ? 'Pengguna' : name;
      });
    }
  }

  void _toast(String m) {
    setState(() => _savedSuccess = m);
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _savedSuccess = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final notifPrefs = ref.watch(notificationPrefsProvider).valueOrNull;
    final hasPhoto =
        profile?.photoPath != null && File(profile!.photoPath!).existsSync();

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(title: const Text('Setelan & Keamanan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
        children: [
          if (_savedSuccess != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ObsidianCard(
                color: AppTheme.emerald.withValues(alpha: 0.14),
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(LucideIcons.circleCheck, size: 18, color: AppTheme.emerald),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _savedSuccess!,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.emerald,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          _SettingsGroup(
            title: 'Profil & Tampilan',
            children: [
              ListTile(
                leading: hasPhoto
                    ? CircleAvatar(
                        radius: 19,
                        backgroundImage: FileImage(File(profile.photoPath!)),
                      )
                    : (profile?.avatarEmoji != null
                        ? Container(
                            width: 38,
                            height: 38,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Color(profile!.avatarColorHex).withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(profile.avatarEmoji!,
                                style: const TextStyle(fontSize: 19)),
                          )
                        : _IconBox(icon: LucideIcons.user, color: AppTheme.emerald)),
                title: Text(
                  profile?.name ?? _name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  (profile?.tagline.isNotEmpty ?? false)
                      ? profile!.tagline
                      : 'Foto, avatar, tanggal gajian & statistik',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: () => context.push('/settings/profile'),
              ),
              const Divider(indent: 68),
              ListTile(
                leading: _IconBox(icon: LucideIcons.bell, color: AppTheme.amber),
                title: const Text(
                  'Notifikasi & Anti-Lupa',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  notifPrefs != null && notifPrefs.dailyReminderEnabled
                      ? 'Pengingat harian ${notifPrefs.formattedTime}${notifPrefs.autoCaptureEnabled ? ' • Auto-Capture aktif' : ''}'
                      : 'Pengingat harian, jatuh tempo & Auto-Capture Bank',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: () => context.push('/settings/notifications'),
              ),
              const Divider(indent: 68),
              Padding(
                padding: const EdgeInsets.all(14),
                child: PillSegmentedBar<ThemeMode>(
                  items: const [
                    (value: ThemeMode.system, label: 'Sistem'),
                    (value: ThemeMode.light, label: 'Terang'),
                    (value: ThemeMode.dark, label: 'Gelap'),
                  ],
                  selected: themeMode,
                  onSelect: (m) => ref.read(themeModeProvider.notifier).setThemeMode(m),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _SettingsGroup(
            title: 'Personalisasi Keuangan',
            children: [
              ListTile(
                leading: _IconBox(icon: LucideIcons.shapes, color: AppTheme.sky),
                title: const Text('Kelola Kategori & 50/30/20',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: const Text('Ikon, Emoji, tag 50/30/20, & gabung kategori'),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: () => context.push('/settings/categories'),
              ),
              const Divider(indent: 68),
              ListTile(
                leading: _IconBox(icon: LucideIcons.handCoins, color: const Color(0xFF8B5CF6)),
                title: const Text('Pelacak Hutang & Piutang',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: const Text('Catat talangan & cicilan antar teman'),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: () => context.push('/debts'),
              ),
              const Divider(indent: 68),
              ListTile(
                leading: _IconBox(icon: LucideIcons.zap, color: AppTheme.amber),
                title: const Text('Template Transaksi 1-Tap',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: const Text('Pencatatan cepat untuk pengeluaran rutin'),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: () => context.push('/quick-add'),
              ),
              const Divider(indent: 68),
              ListTile(
                leading: _IconBox(icon: LucideIcons.sparkles, color: AppTheme.emerald),
                title: const Text('Panduan Setup Awal',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: const Text('Buka ulang wizard dompet & inspirasi kantong'),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: () => context.push('/onboarding'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _SettingsGroup(
            title: 'Keamanan',
            children: [
              SwitchListTile(
                secondary: _IconBox(icon: LucideIcons.lock, color: AppTheme.obsidian),
                title: Text(
                  _pinSet ? 'PIN 4 Digit Aktif' : 'Aktifkan PIN 4 Digit',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: const Text('Kunci aplikasi, kantong terkunci & hapus transaksi',
                    style: TextStyle(fontSize: 11)),
                value: _pinSet,
                onChanged: (v) async {
                  if (v) {
                    await _setupPin(requireCurrent: false);
                  } else {
                    await _disablePin();
                  }
                },
                activeThumbColor: AppTheme.emerald,
              ),
              if (_pinSet) ...[
                const Divider(indent: 68),
                ListTile(
                  leading: _IconBox(icon: LucideIcons.keyRound, color: AppTheme.amber),
                  title: const Text('Ubah PIN', style: TextStyle(fontWeight: FontWeight.w600)),
                  trailing: const Icon(LucideIcons.chevronRight, size: 18),
                  onTap: () => _setupPin(requireCurrent: true),
                ),
                if (_canBiometric) ...[
                  const Divider(indent: 68),
                  SwitchListTile(
                    secondary: _IconBox(icon: LucideIcons.fingerprint, color: AppTheme.emerald),
                    title: const Text('Buka dengan Biometrik',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    subtitle: const Text('Sidik jari / wajah saat membuka aplikasi',
                        style: TextStyle(fontSize: 11)),
                    value: _biometricEnabled,
                    onChanged: (v) async {
                      await ref.read(securityServiceProvider).setBiometricEnabled(v);
                      if (mounted) {
                        setState(() => _biometricEnabled = v);
                        _toast(v ? 'Biometrik diaktifkan' : 'Biometrik dinonaktifkan');
                      }
                    },
                    activeThumbColor: AppTheme.emerald,
                  ),
                ],
              ],
            ],
          ),
          const SizedBox(height: 14),
          _SettingsGroup(
            title: 'Kedaulatan Data (100% Offline)',
            children: [
              ListTile(
                leading: _IconBox(icon: LucideIcons.download, color: AppTheme.sky),
                title: const Text('Cadangkan Database (JSON)',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: const Text('Ekspor seluruh data & pengaturan'),
                trailing: const Text('Ekspor',
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.sky, fontSize: 12)),
                onTap: _exportJson,
              ),
              const Divider(indent: 68),
              ListTile(
                leading: _IconBox(icon: LucideIcons.upload, color: const Color(0xFF6366F1)),
                title: const Text('Pulihkan Data (Restore JSON)',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: const Text('Import file backup sebelumnya'),
                trailing: const Text('Import',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: Color(0xFF6366F1), fontSize: 12)),
                onTap: _importJson,
              ),
              const Divider(indent: 68),
              ListTile(
                leading: _IconBox(icon: LucideIcons.fileSpreadsheet, color: AppTheme.emerald),
                title: const Text('Ekspor Transaksi ke CSV',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: const Text('Kompatibel Excel / Google Sheets'),
                trailing: const Text('CSV',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: AppTheme.emerald, fontSize: 12)),
                onTap: _exportCsv,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _SettingsGroup(
            title: 'Aplikasi & Pembaruan',
            children: [
              ListTile(
                leading: _IconBox(icon: LucideIcons.sparkles, color: AppTheme.emerald),
                title: const Text(
                  'Cek Pembaruan Aplikasi',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: const Text(
                  'Versi terpasang: v${UpdateCheckService.currentVersion} • Cek GitHub Releases / OTA',
                ),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: _openUpdateCheckerDialog,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _SettingsGroup(
            title: 'Zona Berbahaya',
            children: [
              ListTile(
                leading: _IconBox(icon: LucideIcons.trash2, color: AppTheme.rose),
                title: const Text('Hapus Semua Data',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.rose)),
                subtitle: const Text('Kosongkan seluruh rekening, rencana & transaksi'),
                onTap: _resetDatabase,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<bool> _verifyCurrentPin() async {
    final c = TextEditingController();
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Verifikasi PIN Saat Ini'),
          content: TextField(
            controller: c,
            decoration: const InputDecoration(labelText: 'Masukkan PIN saat ini'),
            keyboardType: TextInputType.number,
            maxLength: 4,
            obscureText: true,
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Verifikasi')),
          ],
        ),
      );
      if (ok != true) return false;
      final valid = await ref.read(securityServiceProvider).verifyPin(c.text.trim());
      if (!valid && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PIN saat ini salah')),
        );
      }
      return valid;
    } finally {
      c.dispose();
    }
  }

  Future<void> _disablePin() async {
    final verified = await _verifyCurrentPin();
    if (!verified) return;
    await ref.read(securityServiceProvider).removePin();
    ref.invalidate(pinRequiredProvider);
    if (mounted) {
      setState(() {
        _pinSet = false;
        _biometricEnabled = false;
      });
      _toast('PIN dinonaktifkan');
    }
  }

  Future<void> _setupPin({required bool requireCurrent}) async {
    if (requireCurrent) {
      final verified = await _verifyCurrentPin();
      if (!verified || !mounted) return;
    }

    final pin1 = TextEditingController();
    final pin2 = TextEditingController();
    String? err;
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: Text(requireCurrent ? 'Ubah PIN 4 Digit' : 'Atur PIN 4 Digit'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: pin1,
                  decoration: const InputDecoration(labelText: 'PIN Baru (4 angka)'),
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  obscureText: true,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: pin2,
                  decoration: const InputDecoration(labelText: 'Konfirmasi PIN Baru'),
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  obscureText: true,
                ),
                if (err != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(err!, style: const TextStyle(color: AppTheme.rose, fontSize: 12)),
                  ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
              FilledButton(
                onPressed: () {
                  final p1 = pin1.text.trim();
                  final p2 = pin2.text.trim();
                  if (!RegExp(r'^\d{4}$').hasMatch(p1)) {
                    setDialogState(() => err = 'PIN harus tepat 4 digit angka');
                    return;
                  }
                  if (p1 != p2) {
                    setDialogState(() => err = 'Konfirmasi PIN tidak cocok');
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: const Text('Simpan'),
              ),
            ],
          ),
        ),
      );

      if (ok == true) {
        await ref.read(securityServiceProvider).setPin(pin1.text.trim());
        ref.invalidate(pinRequiredProvider);
        if (mounted) {
          setState(() => _pinSet = true);
          _toast('PIN Keamanan berhasil disimpan');
        }
      }
    } finally {
      pin1.dispose();
      pin2.dispose();
    }
  }

  Future<void> _openUpdateCheckerDialog() async {
    final svc = ref.read(updateCheckServiceProvider);
    final savedRepo = await svc.getConfiguredRepo();
    if (!mounted) return;
    final repoCtrl = TextEditingController(text: savedRepo);
    String? statusMsg;
    bool checking = false;
    String? downloadUrl;

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: const Text('Pembaruan FinTrack'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Versi saat ini: v${UpdateCheckService.currentVersion}',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Hubungkan repositori GitHub Releases Anda (opsional) untuk cek pembaruan langsung dari dalam aplikasi. Untuk update Dart/UI tanpa install ulang APK, Anda juga dapat memakai Shorebird Code Push.',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: repoCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Repo GitHub (owner/repo)',
                      hintText: 'contoh: username/fintrack',
                    ),
                  ),
                  if (statusMsg != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      statusMsg!,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                  if (downloadUrl != null) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: downloadUrl!));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Tautan rilis disalin ke clipboard')),
                        );
                      },
                      icon: const Icon(LucideIcons.copy, size: 14),
                      label: const Text('Salin Link APK Terbaru', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup')),
              FilledButton(
                onPressed: checking
                    ? null
                    : () async {
                        final repo = repoCtrl.text.trim();
                        await svc.setConfiguredRepo(repo);
                        setDialogState(() {
                          checking = true;
                          statusMsg = 'Memeriksa rilis terbaru...';
                          downloadUrl = null;
                        });
                        try {
                          final info = await svc.checkGitHubRelease(repoOverride: repo);
                          setDialogState(() {
                            checking = false;
                            if (info.hasUpdate) {
                              statusMsg =
                                  'Pembaruan v${info.latestVersion} tersedia!\n${info.releaseNotes.isNotEmpty ? info.releaseNotes : ''}';
                              downloadUrl = info.downloadUrl;
                            } else {
                              statusMsg =
                                  'FinTrack Anda sudah versi terbaru (v${info.currentVersion}) ✓';
                            }
                          });
                        } catch (e) {
                          setDialogState(() {
                            checking = false;
                            statusMsg = e.toString().replaceFirst('Exception: ', '');
                          });
                        }
                      },
                child: Text(checking ? 'Memeriksa...' : 'Cek Sekarang'),
              ),
            ],
          ),
        ),
      );
    } finally {
      repoCtrl.dispose();
    }
  }

  Future<void> _exportJson() async {
    try {
      final p = await ref.read(exportImportServiceProvider).exportToFile();
      await SharePlus.instance.share(ShareParams(files: [XFile(p)], text: 'FinTrack Backup'));
      if (mounted) _toast('Database berhasil diekspor ke JSON');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal ekspor: $e')));
      }
    }
  }

  Future<void> _importJson() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (res == null || res.files.single.path == null || !mounted) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Pulihkan Backup'),
          content: const Text('Seluruh data saat ini akan diganti dengan file backup. Lanjutkan?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Pulihkan')),
          ],
        ),
      );
      if (confirm == true) {
        await ref.read(exportImportServiceProvider).importFromFile(res.files.single.path!);
        invalidateFinancialData(ref);
        await _load();
        if (mounted) _toast('Data berhasil dipulihkan!');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal restore: $e')));
      }
    }
  }

  Future<void> _exportCsv() async {
    try {
      final p = await ref.read(exportImportServiceProvider).exportTransactionsCsv();
      await SharePlus.instance.share(ShareParams(files: [XFile(p)]));
      if (mounted) _toast('Laporan CSV berhasil diunduh');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal CSV: $e')));
      }
    }
  }

  Future<void> _resetDatabase() async {
    if (_pinSet) {
      final verified = await _verifyCurrentPin();
      if (!verified || !mounted) return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Database'),
        content: const Text(
          'Semua data rekening, transaksi, budget, dan rencana akan dihapus permanen. Yakin?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.rose),
            child: const Text('Hapus Semua'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      final db = ref.read(databaseProvider);
      await db.transaction(() async {
        await db.delete(db.planAllocationSources).go();
        await db.delete(db.transactions).go();
        await db.delete(db.planAllocations).go();
        await db.delete(db.budgets).go();
        await db.delete(db.quickTemplates).go();
        await db.delete(db.recurringTransactions).go();
        await db.delete(db.accounts).go();
      });
      await db.setSetting('onboarding_done', 'false');
      invalidateFinancialData(ref);
      if (mounted) _toast('Database berhasil dikosongkan');
    }
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 8),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: AppTheme.secondaryText(context),
            ),
          ),
        ),
        ObsidianCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _IconBox extends StatelessWidget {
  const _IconBox({required this.icon, required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final effective =
        (color == AppTheme.obsidian && AppTheme.isDark(context)) ? Colors.white : color;
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: effective.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 19, color: effective),
    );
  }
}
