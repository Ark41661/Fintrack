import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/services/export_import_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

class AutoBackupStatus {
  const AutoBackupStatus({
    required this.enabled,
    required this.encrypted,
    required this.lastBackupAt,
    required this.savedFilesCount,
    this.latestFilePath,
  });

  final bool enabled;
  final bool encrypted;
  final DateTime? lastBackupAt;
  final int savedFilesCount;
  final String? latestFilePath;
}

class AutoBackupService {
  AutoBackupService(this._db, this._exportImport);

  final AppDatabase _db;
  final ExportImportService _exportImport;
  final _secure = const FlutterSecureStorage();

  static const _enabledKey = 'auto_backup_enabled';
  static const _encryptedKey = 'auto_backup_encrypted';
  static const _lastTsKey = 'auto_backup_last_ts';
  static const _passwordSecureKey = 'auto_backup_password_v1';
  static const _maxVersions = 5;
  static const _kdfIterations = 12000;

  // --- Authenticated Pure-Dart Password Encryption (PBKDF-HMAC-SHA256 + CTR + MAC) ---

  static bool isEncryptedBackupContent(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> &&
          decoded['format'] == 'fintrack_encrypted_backup_v1';
    } catch (_) {
      return false;
    }
  }

  static Uint8List _deriveKey(String password, Uint8List salt, String domain) {
    var block = Uint8List.fromList(utf8.encode('$password:$domain'));
    final hmac = Hmac(sha256, salt);
    for (var i = 0; i < _kdfIterations; i++) {
      block = Uint8List.fromList(hmac.convert(block).bytes);
    }
    return block;
  }

  static Uint8List _xorStream(Uint8List data, Uint8List encKey, Uint8List nonce) {
    final out = Uint8List(data.length);
    var offset = 0;
    var counter = 0;
    while (offset < data.length) {
      final counterBytes = ByteData(4)..setUint32(0, counter, Endian.big);
      final input = Uint8List(nonce.length + 4)
        ..setRange(0, nonce.length, nonce)
        ..setRange(nonce.length, nonce.length + 4, counterBytes.buffer.asUint8List());
      final keystream = Hmac(sha256, encKey).convert(input).bytes;
      for (var i = 0; i < keystream.length && offset < data.length; i++, offset++) {
        out[offset] = data[offset] ^ keystream[i];
      }
      counter++;
    }
    return out;
  }

  static String encryptJsonPayload(String plainJson, String password) {
    if (password.trim().length < 4) {
      throw Exception('Password enkripsi minimal 4 karakter.');
    }
    final rng = Random.secure();
    final salt = Uint8List.fromList(List.generate(16, (_) => rng.nextInt(256)));
    final nonce = Uint8List.fromList(List.generate(16, (_) => rng.nextInt(256)));

    final encKey = _deriveKey(password, salt, 'enc');
    final macKey = _deriveKey(password, salt, 'mac');

    final plainBytes = Uint8List.fromList(utf8.encode(plainJson));
    final cipherBytes = _xorStream(plainBytes, encKey, nonce);

    final macInput = Uint8List(salt.length + nonce.length + cipherBytes.length)
      ..setRange(0, salt.length, salt)
      ..setRange(salt.length, salt.length + nonce.length, nonce)
      ..setRange(salt.length + nonce.length, salt.length + nonce.length + cipherBytes.length, cipherBytes);
    final macTag = Hmac(sha256, macKey).convert(macInput).bytes;

    return const JsonEncoder.withIndent('  ').convert({
      'format': 'fintrack_encrypted_backup_v1',
      'salt': base64Encode(salt),
      'nonce': base64Encode(nonce),
      'mac': base64Encode(macTag),
      'ciphertext': base64Encode(cipherBytes),
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  static String decryptJsonPayload(String encryptedContent, String password) {
    final Map<String, dynamic> envelope;
    try {
      envelope = jsonDecode(encryptedContent) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Format file backup terenkripsi tidak valid.');
    }
    if (envelope['format'] != 'fintrack_encrypted_backup_v1') {
      throw Exception('File bukan format backup terenkripsi FinTrack.');
    }

    final salt = base64Decode(envelope['salt'] as String);
    final nonce = base64Decode(envelope['nonce'] as String);
    final expectedMac = base64Decode(envelope['mac'] as String);
    final cipherBytes = base64Decode(envelope['ciphertext'] as String);

    final macKey = _deriveKey(password, salt, 'mac');
    final macInput = Uint8List(salt.length + nonce.length + cipherBytes.length)
      ..setRange(0, salt.length, salt)
      ..setRange(salt.length, salt.length + nonce.length, nonce)
      ..setRange(salt.length + nonce.length, salt.length + nonce.length + cipherBytes.length, cipherBytes);
    final actualMac = Hmac(sha256, macKey).convert(macInput).bytes;

    if (!_constantTimeEquals(actualMac, expectedMac)) {
      throw Exception('Password salah atau file backup telah rusak.');
    }

    final encKey = _deriveKey(password, salt, 'enc');
    final plainBytes = _xorStream(cipherBytes, encKey, nonce);
    return utf8.decode(plainBytes);
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  // --- Encrypted Manual Export / Import ---

  Future<String> exportEncryptedToFile(String password) async {
    final plainMap = await _exportImport.exportToJson();
    final plain = jsonEncode(plainMap);
    final encrypted = encryptJsonPayload(plain, password);
    final dir = await getApplicationDocumentsDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final file = File('${dir.path}/fintrack_encrypted_backup_$ts.json');
    await file.writeAsString(encrypted, flush: true);
    return file.path;
  }

  Future<void> importPossiblyEncryptedFile(
    String filePath, {
    String? password,
  }) async {
    final content = await File(filePath).readAsString();
    if (isEncryptedBackupContent(content)) {
      if (password == null || password.isEmpty) {
        throw Exception('PASSWORD_REQUIRED');
      }
      final decrypted = decryptJsonPayload(content, password);
      await _exportImport.importFromJson(jsonDecode(decrypted) as Map<String, dynamic>);
    } else {
      await _exportImport.importFromJson(jsonDecode(content) as Map<String, dynamic>);
    }
  }

  // --- Weekly Scheduled Auto-Backup (Local Rotating 5 Versions) ---

  Future<Directory> _backupDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/FinTrack_Backups');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<void> configureAutoBackup({
    required bool enabled,
    required bool encrypted,
    String? password,
  }) async {
    await _db.setSetting(_enabledKey, enabled.toString());
    await _db.setSetting(_encryptedKey, encrypted.toString());
    if (encrypted && password != null && password.trim().length >= 4) {
      await _secure.write(key: _passwordSecureKey, value: password.trim());
    } else if (!encrypted) {
      await _secure.delete(key: _passwordSecureKey);
    }
  }

  Future<AutoBackupStatus> getStatus() async {
    final enabled = (await _db.getSetting(_enabledKey)) == 'true';
    final encrypted = (await _db.getSetting(_encryptedKey)) == 'true';
    final tsRaw = await _db.getSetting(_lastTsKey);
    final lastAt = tsRaw != null ? DateTime.tryParse(tsRaw) : null;

    int count = 0;
    String? latestPath;
    try {
      final dir = await _backupDir();
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      count = files.length;
      if (files.isNotEmpty) latestPath = files.first.path;
    } catch (_) {}

    return AutoBackupStatus(
      enabled: enabled,
      encrypted: encrypted,
      lastBackupAt: lastAt,
      savedFilesCount: count,
      latestFilePath: latestPath,
    );
  }

  Future<String?> runBackupNow({bool onlyIfWeeklyDue = false}) async {
    final enabled = (await _db.getSetting(_enabledKey)) == 'true';
    if (onlyIfWeeklyDue && !enabled) return null;

    if (onlyIfWeeklyDue) {
      final lastRaw = await _db.getSetting(_lastTsKey);
      final last = lastRaw != null ? DateTime.tryParse(lastRaw) : null;
      if (last != null && DateTime.now().difference(last).inDays < 7) {
        return null;
      }
    }

    final encrypted = (await _db.getSetting(_encryptedKey)) == 'true';
    final plainMap = await _exportImport.exportToJson();
    final plain = const JsonEncoder.withIndent('  ').convert(plainMap);
    String payload = plain;
    var ext = 'json';

    if (encrypted) {
      final pw = await _secure.read(key: _passwordSecureKey);
      if (pw != null && pw.length >= 4) {
        payload = encryptJsonPayload(plain, pw);
        ext = 'enc.json';
      }
    }

    final dir = await _backupDir();
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final file = File('${dir.path}/fintrack_auto_$stamp.$ext');
    await file.writeAsString(payload, flush: true);
    await _db.setSetting(_lastTsKey, now.toIso8601String());

    // Keep only the latest 5 auto-backups
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    for (final old in files.skip(_maxVersions)) {
      try {
        await old.delete();
      } catch (_) {}
    }

    return file.path;
  }
}
