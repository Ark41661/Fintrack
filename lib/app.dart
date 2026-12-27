import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/router/app_router.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/features/settings/screens/lock_screen.dart';
import 'package:fintrack/features/shell/main_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class FinTrackApp extends ConsumerStatefulWidget {
  const FinTrackApp({super.key});

  @override
  ConsumerState<FinTrackApp> createState() => _FinTrackAppState();
}

class _FinTrackAppState extends ConsumerState<FinTrackApp> with WidgetsBindingObserver {
  bool _locked = false;
  bool _initialLockEvaluated = false;
  DateTime? _pausedAt;
  int _autoLockSeconds = 30;
  String? _pendingActionAfterUnlock;

  static const _nativeChannel = MethodChannel('com.fintrack.fintrack/native');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkInitialLock();
    _ensureCategories();
    _initNotificationsAndShortcuts();
  }

  Future<void> _initNotificationsAndShortcuts() async {
    try {
      final notifSvc = ref.read(notificationServiceProvider);
      await notifSvc.initialize(onTap: _handleExternalAction);
      await notifSvc.syncScheduledNotifications();
      final prefs = await notifSvc.getPreferences();
      final bridge = ref.read(nativeBridgeServiceProvider);
      await bridge.setAutoCaptureEnabled(prefs.autoCaptureEnabled);

      final privacyEnabled =
          await ref.read(securityServiceProvider).isPrivacyScreenEnabled();
      await bridge.setPrivacyScreenEnabled(privacyEnabled);

      // Jalankan auto-backup mingguan secara diam-diam di background jika sudah waktunya
      await ref.read(autoBackupServiceProvider).runBackupNow(onlyIfWeeklyDue: true);

      // Cek & unduh Shorebird OTA patch di background tanpa menghambat startup (aman saat offline)
      ref.read(updateCheckServiceProvider).checkAndDownloadOtaPatchSilent();

      _nativeChannel.setMethodCallHandler((call) async {
        if (call.method == 'onLaunchAction') {
          _handleExternalAction(call.arguments?.toString());
        }
      });

      final initialAction = await bridge.consumeLaunchAction();
      if (initialAction != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _handleExternalAction(initialAction);
        });
      }
    } catch (_) {}
  }

  void _handleExternalAction(String? action) {
    if (!mounted || action == null) return;
    if (_locked || !_initialLockEvaluated) {
      // Simpan aksi agar langsung dieksekusi begitu user selesai membuka PIN/Biometrik!
      _pendingActionAfterUnlock = action;
      return;
    }
    if (action == 'debts') {
      appRouter.push('/debts');
      return;
    }
    if (action == 'quick_record') {
      final navCtx = appRouter.routerDelegate.navigatorKey.currentContext;
      if (navCtx != null) {
        openQuickActionSheet(navCtx, autoFocusSmartInput: true);
      }
    }
  }

  Future<void> _ensureCategories() async {
    try {
      await ref.read(databaseProvider).ensureDemoData();
      ref.invalidate(allCategoriesProvider);
      ref.invalidate(expenseCategoriesProvider);
      ref.invalidate(incomeCategoriesProvider);
    } catch (_) {}
  }

  Future<void> _checkInitialLock() async {
    try {
      final sec = ref.read(securityServiceProvider);
      final pinSet = await sec.isPinSet();
      final delay = await sec.getAutoLockSeconds();
      if (mounted) {
        setState(() {
          _locked = pinSet;
          _autoLockSeconds = delay;
          _initialLockEvaluated = true;
        });
        if (!pinSet && _pendingActionAfterUnlock != null) {
          final pending = _pendingActionAfterUnlock;
          _pendingActionAfterUnlock = null;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _handleExternalAction(pending);
          });
        }
      }
    } catch (_) {
      if (mounted) setState(() => _initialLockEvaluated = true);
    }
  }

  Future<void> _refreshAutoLockSetting() async {
    try {
      _autoLockSeconds =
          await ref.read(securityServiceProvider).getAutoLockSeconds();
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
      _refreshAutoLockSetting();
      final pinRequired = ref.read(pinRequiredProvider).valueOrNull ?? false;
      if (pinRequired && _autoLockSeconds == 0 && !_locked && mounted) {
        setState(() => _locked = true);
      }
    } else if (state == AppLifecycleState.resumed) {
      ref.invalidate(capturedDraftsProvider);
      ref.invalidate(habitStatusProvider);

      final pinRequired = ref.read(pinRequiredProvider).valueOrNull ?? false;
      if (pinRequired && !_locked && _pausedAt != null) {
        final elapsed = DateTime.now().difference(_pausedAt!).inSeconds;
        if (elapsed >= _autoLockSeconds && mounted) {
          setState(() => _locked = true);
        }
      }
      _pausedAt = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pinRequired = ref.watch(pinRequiredProvider).valueOrNull ?? false;
    final themeMode = ref.watch(themeModeProvider);
    final showLockOverlay = _initialLockEvaluated && _locked && pinRequired;

    return MaterialApp.router(
      title: 'FinTrack',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: appRouter,
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        return Stack(
          children: [
            ?child,
            if (showLockOverlay)
              Positioned.fill(
                child: LockScreen(
                  onUnlocked: () {
                    if (!mounted) return;
                    setState(() => _locked = false);
                    final pending = _pendingActionAfterUnlock;
                    _pendingActionAfterUnlock = null;
                    if (pending != null) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        _handleExternalAction(pending);
                      });
                    }
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
