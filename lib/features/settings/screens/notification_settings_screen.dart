import 'package:fintrack/core/domain/services/notification_service.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/core/widgets/obsidian_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen>
    with WidgetsBindingObserver {
  NotificationPreferences _prefs = const NotificationPreferences();
  bool _loading = true;
  bool _listenerGranted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshListenerStatus();
    }
  }

  Future<void> _refreshListenerStatus() async {
    final granted =
        await ref.read(nativeBridgeServiceProvider).isNotificationListenerEnabled();
    if (mounted) setState(() => _listenerGranted = granted);
  }

  Future<void> _load() async {
    final p = await ref.read(notificationServiceProvider).getPreferences();
    final granted =
        await ref.read(nativeBridgeServiceProvider).isNotificationListenerEnabled();
    if (mounted) {
      setState(() {
        _prefs = p;
        _listenerGranted = granted;
        _loading = false;
      });
    }
  }

  Future<void> _updatePrefs(NotificationPreferences next) async {
    HapticFeedback.selectionClick();
    setState(() => _prefs = next);
    final notifSvc = ref.read(notificationServiceProvider);
    if (next.dailyReminderEnabled || next.debtDueAlert) {
      await notifSvc.requestPermission();
    }
    await notifSvc.savePreferences(next);
    await ref
        .read(nativeBridgeServiceProvider)
        .setAutoCaptureEnabled(next.autoCaptureEnabled);
    ref.invalidate(notificationPrefsProvider);
    ref.invalidate(capturedDraftsProvider);
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _prefs.dailyReminderHour,
        minute: _prefs.dailyReminderMinute,
      ),
    );
    if (picked != null) {
      await _updatePrefs(_prefs.copyWith(
        dailyReminderHour: picked.hour,
        dailyReminderMinute: picked.minute,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.secondaryText(context);

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(title: const Text('Notifikasi & Anti-Lupa')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
              children: [
                // Daily Reminder Section
                _SectionTitle('PENGINGAT HARIAN (100% OFFLINE)'),
                ObsidianCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: _NotifIconBox(
                          icon: LucideIcons.bell,
                          color: AppTheme.emerald,
                        ),
                        title: const Text(
                          'Pengingat Catat Harian',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        subtitle: const Text(
                          'Ingatkan saya setiap malam agar tidak lupa mencatat',
                          style: TextStyle(fontSize: 11),
                        ),
                        value: _prefs.dailyReminderEnabled,
                        activeThumbColor: AppTheme.emerald,
                        onChanged: (v) =>
                            _updatePrefs(_prefs.copyWith(dailyReminderEnabled: v)),
                      ),
                      if (_prefs.dailyReminderEnabled) ...[
                        const Divider(indent: 68),
                        ListTile(
                          leading: _NotifIconBox(
                            icon: LucideIcons.clock,
                            color: AppTheme.sky,
                          ),
                          title: const Text(
                            'Jam Pengingat',
                            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          subtitle: const Text('Ketuk untuk mengubah jadwal harian'),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppTheme.emerald.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              _prefs.formattedTime,
                              style: AppTheme.moneyStyle(
                                context,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.emerald,
                              ),
                            ),
                          ),
                          onTap: _pickReminderTime,
                        ),
                      ],
                      const Divider(indent: 68),
                      ListTile(
                        leading: _NotifIconBox(
                          icon: LucideIcons.sparkles,
                          color: AppTheme.amber,
                        ),
                        title: const Text(
                          'Kirim Notifikasi Uji Coba',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        subtitle: const Text('Pastikan izin notifikasi HP Anda sudah aktif'),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18),
                        onTap: () async {
                          await ref
                              .read(notificationServiceProvider)
                              .showTestNotification();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Notifikasi uji coba dikirim!'),
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Smart Alerts Section
                _SectionTitle('PERINGATAN KEUANGAN'),
                ObsidianCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: _NotifIconBox(
                          icon: LucideIcons.handCoins,
                          color: const Color(0xFF8B5CF6),
                        ),
                        title: const Text(
                          'Jatuh Tempo Hutang & Piutang',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        subtitle: const Text(
                          'Kirim pengingat pukul 09:00 di hari jatuh tempo',
                          style: TextStyle(fontSize: 11),
                        ),
                        value: _prefs.debtDueAlert,
                        activeThumbColor: AppTheme.emerald,
                        onChanged: (v) =>
                            _updatePrefs(_prefs.copyWith(debtDueAlert: v)),
                      ),
                      const Divider(indent: 68),
                      SwitchListTile(
                        secondary: _NotifIconBox(
                          icon: LucideIcons.repeat,
                          color: AppTheme.sky,
                        ),
                        title: const Text(
                          'Pengingat Tagihan Rutin',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        subtitle: const Text(
                          'Tampilkan banner pengingat tagihan jatuh tempo di Beranda',
                          style: TextStyle(fontSize: 11),
                        ),
                        value: _prefs.recurringBillsAlert,
                        activeThumbColor: AppTheme.emerald,
                        onChanged: (v) =>
                            _updatePrefs(_prefs.copyWith(recurringBillsAlert: v)),
                      ),
                      const Divider(indent: 68),
                      SwitchListTile(
                        secondary: _NotifIconBox(
                          icon: LucideIcons.triangleAlert,
                          color: AppTheme.rose,
                        ),
                        title: const Text(
                          'Peringatan Batas Anggaran',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        subtitle: const Text(
                          'Peringatkan saat transaksi mendekati / melewati budget',
                          style: TextStyle(fontSize: 11),
                        ),
                        value: _prefs.budgetAlert,
                        activeThumbColor: AppTheme.emerald,
                        onChanged: (v) =>
                            _updatePrefs(_prefs.copyWith(budgetAlert: v)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Android Native Auto-Capture Section
                _SectionTitle('AUTO-CAPTURE NOTIFIKASI BANK & E-WALLET (OFFLINE)'),
                ObsidianCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _NotifIconBox(
                            icon: LucideIcons.zap,
                            color: AppTheme.emerald,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Tangkap Mutasi Otomatis ke Draft',
                                  style: TextStyle(
                                      fontSize: 14, fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  _listenerGranted
                                      ? 'Izin Akses Notifikasi: Aktif ✓'
                                      : 'Izin Akses Notifikasi: Belum Diaktifkan',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _listenerGranted
                                        ? AppTheme.emerald
                                        : AppTheme.amber,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: _prefs.autoCaptureEnabled,
                            activeThumbColor: AppTheme.emerald,
                            onChanged: (v) async {
                              if (v && !_listenerGranted) {
                                await ref
                                    .read(nativeBridgeServiceProvider)
                                    .openNotificationListenerSettings();
                              }
                              await _updatePrefs(
                                  _prefs.copyWith(autoCaptureEnabled: v));
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'FinTrack membaca notifikasi transaksi dari BCA, Mandiri, BRI, BNI, Jago, SeaBank, GoPay, OVO, DANA, ShopeePay, dan QRIS secara 100% lokal di HP Anda (0 server). Notifikasi akan masuk ke Kotak Masuk Draft di Beranda agar Anda tinggal 1-tap Simpan.',
                        style: TextStyle(fontSize: 11.5, color: secondary, height: 1.4),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => ref
                              .read(nativeBridgeServiceProvider)
                              .openNotificationListenerSettings(),
                          icon: const Icon(LucideIcons.settings, size: 15),
                          label: Text(
                            _listenerGranted
                                ? 'Kelola Izin Akses Notifikasi Android'
                                : 'Aktifkan Izin Akses Notifikasi Android',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                      if (!_listenerGranted) ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: TextButton.icon(
                            onPressed: () => ref
                                .read(nativeBridgeServiceProvider)
                                .openAppDetailsSettings(),
                            icon: const Icon(LucideIcons.lockOpen, size: 14),
                            label: const Text(
                              'Tombol terkunci (Android 13+)? Buka Info Aplikasi → Izinkan setelan dibatasi',
                              style: TextStyle(fontSize: 11),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                ObsidianCard(
                  color: AppTheme.sky.withValues(alpha: 0.10),
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(LucideIcons.info, size: 17, color: AppTheme.sky),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Tips Anti-Lupa 1 Detik: Geser panel atas HP Android Anda → Edit Quick Settings → tambahkan tombol "Catat FinTrack", atau tekan-tahan ikon FinTrack di Home Screen untuk langsung masuk Catat Kilat!',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.primaryText(context),
                            height: 1.4,
                          ),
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
          color: AppTheme.secondaryText(context),
        ),
      ),
    );
  }
}

class _NotifIconBox extends StatelessWidget {
  const _NotifIconBox({required this.icon, required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 18, color: color),
    );
  }
}
