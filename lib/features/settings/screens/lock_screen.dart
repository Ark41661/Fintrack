import 'dart:async';
import 'dart:math' as math;

import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Layar Kunci Obsidian Wealth Banking PIN Pad:
/// - Custom numeric keypad (tanpa keyboard sistem yang menutupi layar)
/// - 4 titik PIN animasi + shake & haptic saat salah
/// - Biometrik otomatis & tombol cepat di keypad
/// - Cooldown 30 detik setelah 5x percobaan gagal berturut-turut
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key, required this.onUnlocked});

  final VoidCallback onUnlocked;

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen>
    with SingleTickerProviderStateMixin {
  String _pin = '';
  String _error = '';
  bool _showBiometric = false;
  bool _verifying = false;
  bool _biometricInFlight = false;
  int _failedAttempts = 0;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  late final AnimationController _shakeCtrl;

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _initBiometric());
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _shakeCtrl.dispose();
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

  Future<void> _tryBiometric() async {
    if (_biometricInFlight || _cooldownSeconds > 0) return;
    _biometricInFlight = true;
    try {
      final ok = await ref.read(securityServiceProvider).authenticateWithBiometric();
      if (ok && mounted) {
        HapticFeedback.mediumImpact();
        widget.onUnlocked();
      }
    } finally {
      _biometricInFlight = false;
    }
  }

  void _onDigit(String digit) {
    if (_verifying || _cooldownSeconds > 0 || _pin.length >= 4) return;
    HapticFeedback.lightImpact();
    setState(() {
      _error = '';
      _pin += digit;
    });
    if (_pin.length == 4) {
      _verifyPin();
    }
  }

  void _onBackspace() {
    if (_verifying || _pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _error = '';
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSeconds = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        timer.cancel();
        setState(() {
          _cooldownSeconds = 0;
          _failedAttempts = 0;
          _error = '';
        });
      } else {
        setState(() => _cooldownSeconds--);
      }
    });
  }

  Future<void> _verifyPin() async {
    if (_verifying) return;
    setState(() => _verifying = true);
    try {
      final valid = await ref.read(securityServiceProvider).verifyPin(_pin);
      if (!mounted) return;
      if (valid) {
        HapticFeedback.mediumImpact();
        widget.onUnlocked();
      } else {
        HapticFeedback.heavyImpact();
        _shakeCtrl.forward(from: 0);
        _failedAttempts++;
        if (_failedAttempts >= 5) {
          setState(() {
            _pin = '';
            _error = 'Terlalu banyak percobaan salah';
          });
          _startCooldown(30);
        } else {
          final remaining = 5 - _failedAttempts;
          setState(() {
            _pin = '';
            _error = 'PIN salah • Sisa $remaining percobaan';
          });
        }
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final userName = profile?.name ?? 'Pengguna';

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0A101E), Color(0xFF0F172A), Color(0xFF0B1324)],
            ),
          ),
          child: Stack(
            children: [
              // Subtle ambient emerald glow top-center
              Positioned(
                top: -80,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    width: 260,
                    height: 260,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppTheme.emerald.withValues(alpha: 0.20),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    const Spacer(flex: 2),
                    // Monogram Emblem
                    Container(
                      width: 68,
                      height: 68,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: AppTheme.emeraldBright.withValues(alpha: 0.40),
                          width: 1.4,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.emerald.withValues(alpha: 0.20),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Icon(
                        LucideIcons.shieldCheck,
                        size: 32,
                        color: AppTheme.emeraldBright,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Halo, $userName',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _cooldownSeconds > 0
                          ? 'Coba lagi dalam $_cooldownSeconds detik'
                          : 'Masukkan 4 digit PIN keamanan Anda',
                      style: TextStyle(
                        color: _cooldownSeconds > 0
                            ? const Color(0xFFFDA4AF)
                            : const Color(0xFF94A3B8),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 28),

                    // 4 Animated PIN Dots with Shake on Error
                    AnimatedBuilder(
                      animation: _shakeCtrl,
                      builder: (context, child) {
                        final offset = math.sin(_shakeCtrl.value * math.pi * 6) *
                            12 *
                            (1 - _shakeCtrl.value);
                        return Transform.translate(
                          offset: Offset(offset, 0),
                          child: child,
                        );
                      },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(4, (idx) {
                          final filled = idx < _pin.length;
                          final isErr = _error.isNotEmpty && _pin.isEmpty;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            margin: const EdgeInsets.symmetric(horizontal: 11),
                            width: filled ? 18 : 15,
                            height: filled ? 18 : 15,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: filled
                                  ? AppTheme.emeraldBright
                                  : Colors.transparent,
                              border: Border.all(
                                color: isErr
                                    ? AppTheme.rose
                                    : filled
                                        ? AppTheme.emeraldBright
                                        : Colors.white.withValues(alpha: 0.30),
                                width: 2,
                              ),
                              boxShadow: filled
                                  ? [
                                      BoxShadow(
                                        color: AppTheme.emeraldBright
                                            .withValues(alpha: 0.45),
                                        blurRadius: 10,
                                      ),
                                    ]
                                  : null,
                            ),
                          );
                        }),
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 20,
                      child: _error.isNotEmpty
                          ? Text(
                              _error,
                              style: const TextStyle(
                                color: Color(0xFFFDA4AF),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          : (_verifying
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppTheme.emeraldBright,
                                  ),
                                )
                              : const SizedBox.shrink()),
                    ),
                    const Spacer(flex: 2),

                    // Custom Obsidian Banking Keypad
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 36),
                      child: Column(
                        children: [
                          _buildKeyRow(['1', '2', '3']),
                          const SizedBox(height: 14),
                          _buildKeyRow(['4', '5', '6']),
                          const SizedBox(height: 14),
                          _buildKeyRow(['7', '8', '9']),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _KeypadActionButton(
                                icon: _showBiometric ? LucideIcons.fingerprint : null,
                                color: AppTheme.emeraldBright,
                                tooltip: 'Buka dengan Biometrik',
                                onTap: _showBiometric ? _tryBiometric : null,
                              ),
                              _KeypadDigitButton(
                                digit: '0',
                                enabled: _cooldownSeconds == 0,
                                onTap: () => _onDigit('0'),
                              ),
                              _KeypadActionButton(
                                icon: _pin.isNotEmpty ? LucideIcons.chevronLeft : null,
                                color: Colors.white.withValues(alpha: 0.85),
                                tooltip: 'Hapus digit',
                                onTap: _pin.isNotEmpty ? _onBackspace : null,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Spacer(flex: 2),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKeyRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits
          .map((d) => _KeypadDigitButton(
                digit: d,
                enabled: _cooldownSeconds == 0,
                onTap: () => _onDigit(d),
              ))
          .toList(),
    );
  }
}

class _KeypadDigitButton extends StatelessWidget {
  const _KeypadDigitButton({
    required this.digit,
    required this.enabled,
    required this.onTap,
  });

  final String digit;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        customBorder: const CircleBorder(),
        splashColor: AppTheme.emeraldBright.withValues(alpha: 0.22),
        highlightColor: Colors.white.withValues(alpha: 0.10),
        child: Container(
          width: 72,
          height: 72,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: enabled ? 0.07 : 0.03),
            border: Border.all(
              color: Colors.white.withValues(alpha: enabled ? 0.10 : 0.04),
            ),
          ),
          child: Text(
            digit,
            style: TextStyle(
              fontFamily: AppTheme.fontFamily,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: enabled ? Colors.white : Colors.white.withValues(alpha: 0.3),
              fontSize: 26,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _KeypadActionButton extends StatelessWidget {
  const _KeypadActionButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  final IconData? icon;
  final Color color;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (icon == null) {
      return const SizedBox(width: 72, height: 72);
    }
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          splashColor: color.withValues(alpha: 0.22),
          child: SizedBox(
            width: 72,
            height: 72,
            child: Icon(icon, size: 26, color: color),
          ),
        ),
      ),
    );
  }
}
