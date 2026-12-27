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
      await ref
          .read(nativeBridgeServiceProvider)
          .setAutoCaptureEnabled(prefs.autoCaptureEnabled);

      _nativeChannel.setMethodCallHandler((call) async {
        if (call.method == 'onLaunchAction') {
          _handleExternalAction(call.arguments?.toString());
        }
      });

      final initialAction =
          await ref.read(nativeBridgeServiceProvider).consumeLaunchAction();
      if (initialAction != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _handleExternalAction(initialAction);
        });
      }
    } catch (_) {}
  }

  void _handleExternalAction(String? action) {
    if (!mounted || action == null || _locked) return;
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
      final pinSet = await ref.read(securityServiceProvider).isPinSet();
      if (mounted) {
        setState(() {
          _locked = pinSet;
          _initialLockEvaluated = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _initialLockEvaluated = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      final pinRequired = ref.read(pinRequiredProvider).valueOrNull ?? false;
      if (pinRequired && !_locked && mounted) {
        setState(() => _locked = true);
      }
    } else if (state == AppLifecycleState.resumed) {
      ref.invalidate(capturedDraftsProvider);
      ref.invalidate(habitStatusProvider);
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
                    if (mounted) setState(() => _locked = false);
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
