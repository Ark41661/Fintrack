import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class SecurityService {
  SecurityService(this._db);

  final AppDatabase _db;
  final _storage = const FlutterSecureStorage();
  final _localAuth = LocalAuthentication();
  static const _pinKey = 'pin_hash';
  static const _pinSaltKey = 'pin_salt';
  static const _biometricKey = 'biometric_enabled';
  static const _autoLockKey = 'auto_lock_seconds';
  static const _privacyScreenKey = 'privacy_screen_enabled';
  static const _hashIterations = 10000;

  static const autoLockOptions = <(int seconds, String label)>[
    (0, 'Segera saat keluar'),
    (30, 'Setelah 30 detik'),
    (60, 'Setelah 1 menit'),
    (300, 'Setelah 5 menit'),
  ];

  static String autoLockLabel(int seconds) {
    for (final opt in autoLockOptions) {
      if (opt.$1 == seconds) return opt.$2;
    }
    return seconds == 0 ? 'Segera saat keluar' : 'Setelah $seconds detik';
  }

  String _generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  String _hashPinWithSalt(String pin, String salt) {
    List<int> digest = utf8.encode('$salt:$pin');
    for (var i = 0; i < _hashIterations; i++) {
      digest = sha256.convert(digest).bytes;
    }
    return base64UrlEncode(digest);
  }

  Future<bool> isPinSet() async {
    final hash = await _storage.read(key: _pinKey);
    return hash != null && hash.isNotEmpty;
  }

  Future<void> setPin(String pin) async {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      throw Exception('PIN harus 4 digit angka');
    }
    final salt = _generateSalt();
    final hash = _hashPinWithSalt(pin, salt);
    await _storage.write(key: _pinSaltKey, value: salt);
    await _storage.write(key: _pinKey, value: hash);
    await _db.setSetting('pin_set', 'true');
  }

  Future<bool> verifyPin(String pin) async {
    final stored = await _storage.read(key: _pinKey);
    if (stored == null || stored.isEmpty) return false;
    final salt = await _storage.read(key: _pinSaltKey);

    if (salt != null && salt.isNotEmpty) {
      return stored == _hashPinWithSalt(pin, salt);
    }

    // Kompatibilitas hash legacy (SHA-256 tanpa salt): verifikasi lalu migrasi otomatis.
    final legacyHash = sha256.convert(utf8.encode(pin)).toString();
    if (stored == legacyHash) {
      await setPin(pin);
      return true;
    }
    return false;
  }

  Future<void> removePin() async {
    await _storage.delete(key: _pinKey);
    await _storage.delete(key: _pinSaltKey);
    await _storage.delete(key: _biometricKey);
    await _db.setSetting('pin_set', 'false');
  }

  Future<bool> isBiometricEnabled() async {
    final val = await _storage.read(key: _biometricKey);
    return val == 'true';
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    await _storage.write(key: _biometricKey, value: enabled.toString());
  }

  Future<int> getAutoLockSeconds() async {
    final raw = await _db.getSetting(_autoLockKey);
    return int.tryParse(raw ?? '') ?? 30;
  }

  Future<void> setAutoLockSeconds(int seconds) async {
    await _db.setSetting(_autoLockKey, seconds.clamp(0, 3600).toString());
  }

  Future<bool> isPrivacyScreenEnabled() async {
    final raw = await _db.getSetting(_privacyScreenKey);
    return raw == 'true';
  }

  Future<void> setPrivacyScreenEnabled(bool enabled) async {
    await _db.setSetting(_privacyScreenKey, enabled.toString());
  }

  Future<bool> canUseBiometric() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      if (!supported || !canCheck) return false;
      final available = await _localAuth.getAvailableBiometrics();
      return available.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateWithBiometric() async {
    try {
      return await _localAuth.authenticate(
        localizedReason: 'Autentikasi untuk membuka FinTrack',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }
}
