import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key, required this.onUnlocked});

  final VoidCallback onUnlocked;

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final _pinController = TextEditingController();
  String _error = '';
  bool _showBiometric = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initBiometric());
  }

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _initBiometric() async {
    final security = ref.read(securityServiceProvider);
    final enabled = await security.isBiometricEnabled();
    final canUse = await security.canUseBiometric();
    if (!mounted) return;
    if (enabled && canUse) {
      setState(() => _showBiometric = true);
      await _tryBiometric();
    }
  }

  Future<void> _verifyPin() async {
    final valid = await ref.read(securityServiceProvider).verifyPin(_pinController.text.trim());
    if (!mounted) return;
    if (valid) {
      widget.onUnlocked();
    } else {
      setState(() {
        _error = 'PIN salah, silakan coba lagi';
        _pinController.clear();
      });
    }
  }

  Future<void> _tryBiometric() async {
    final security = ref.read(securityServiceProvider);
    final ok = await security.authenticateWithBiometric();
    if (ok && mounted) {
      widget.onUnlocked();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppTheme.royalBlue.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Icon(Icons.lock_rounded, size: 36, color: AppTheme.royalBlue),
                ),
                const SizedBox(height: 20),
                const Text(
                  'FinTrack Terkunci',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Masukkan 4 digit PIN untuk melanjutkan',
                  style: TextStyle(fontSize: 12, color: AppTheme.secondaryText(context)),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _pinController,
                  decoration: InputDecoration(
                    labelText: 'PIN 4 Digit',
                    errorText: _error.isEmpty ? null : _error,
                    counterText: '',
                  ),
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  obscureText: true,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 10,
                  ),
                  onChanged: (v) {
                    if (_error.isNotEmpty) setState(() => _error = '');
                    if (v.length == 4) _verifyPin();
                  },
                  onSubmitted: (_) => _verifyPin(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _verifyPin,
                    child: const Text('Buka Aplikasi'),
                  ),
                ),
                if (_showBiometric) ...[
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: _tryBiometric,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('Gunakan Biometrik'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
