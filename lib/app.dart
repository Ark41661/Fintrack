import 'package:fintrack/core/router/app_router.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:fintrack/features/settings/screens/lock_screen.dart';
import 'package:fintrack/core/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class FinTrackApp extends ConsumerStatefulWidget {
  const FinTrackApp({super.key});

  @override
  ConsumerState<FinTrackApp> createState() => _FinTrackAppState();
}

class _FinTrackAppState extends ConsumerState<FinTrackApp> with WidgetsBindingObserver {
  bool _locked = false;
  bool _pinRequired = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkLock();
    _ensureCategories();
  }

  Future<void> _ensureCategories() async {
    try {
      await ref.read(databaseProvider).ensureDemoData();
      ref.invalidate(expenseCategoriesProvider);
      ref.invalidate(incomeCategoriesProvider);
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _pinRequired) {
      setState(() => _locked = true);
    }
  }

  Future<void> _checkLock() async {
    final pinSet = await ref.read(securityServiceProvider).isPinSet();
    if (mounted) {
      setState(() {
        _pinRequired = pinSet;
        _locked = pinSet;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_locked && _pinRequired) {
      return MaterialApp(
        theme: AppTheme.light(),
        home: LockScreen(onUnlocked: () => setState(() => _locked = false)),
      );
    }

    return MaterialApp.router(
      title: 'FinTrack',
      theme: AppTheme.light(),
      routerConfig: appRouter,
      debugShowCheckedModeBanner: false,
    );
  }
}
