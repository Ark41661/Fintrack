import 'package:fintrack/core/providers/providers.dart';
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

  Future<void> _verifyPin() async {
    final valid = await ref.read(securityServiceProvider).verifyPin(_pinController.text);
    if (valid) {
      widget.onUnlocked();
    } else {
      setState(() => _error = 'PIN salah');
    }
  }

  Future<void> _tryBiometric() async {
    final security = ref.read(securityServiceProvider);
    if (await security.isBiometricEnabled() && await security.canUseBiometric()) {
      final ok = await security.authenticateWithBiometric();
      if (ok) widget.onUnlocked();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock, size: 64),
              const SizedBox(height: 24),
              const Text('FinTrack Terkunci', style: TextStyle(fontSize: 20)),
              const SizedBox(height: 24),
              TextField(
                controller: _pinController,
                decoration: InputDecoration(
                  labelText: 'Masukkan PIN',
                  errorText: _error.isEmpty ? null : _error,
                ),
                keyboardType: TextInputType.number,
                maxLength: 4,
                obscureText: true,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _verifyPin, child: const Text('Buka')),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _tryBiometric,
                icon: const Icon(Icons.fingerprint),
                label: const Text('Gunakan Biometrik'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
