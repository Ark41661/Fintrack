import 'dart:convert';
import 'dart:io';

import 'package:fintrack/core/database/app_database.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

class OtaPatchResult {
  const OtaPatchResult({
    required this.isEngineAvailable,
    required this.currentPatchNumber,
    required this.restartRequired,
    required this.message,
  });

  final bool isEngineAvailable;
  final int? currentPatchNumber;
  final bool restartRequired;
  final String message;
}

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.hasUpdate,
    this.releaseNotes = '',
    this.downloadUrl,
    this.isDirectApk = false,
  });

  final String currentVersion;
  final String latestVersion;
  final bool hasUpdate;
  final String releaseNotes;
  final String? downloadUrl;
  final bool isDirectApk;
}

class UpdateCheckService {
  UpdateCheckService(this._db);

  final AppDatabase _db;
  final ShorebirdUpdater _shorebird = ShorebirdUpdater();

  static const String currentVersion = '1.2.0';
  static const String defaultRepo = 'Ark41661/Fintrack';
  static const String _repoSettingKey = 'github_update_repo';

  bool get isOtaAvailable {
    try {
      return _shorebird.isAvailable;
    } catch (_) {
      return false;
    }
  }

  Future<int?> getCurrentOtaPatchNumber() async {
    try {
      if (!_shorebird.isAvailable) return null;
      final patch = await _shorebird.readCurrentPatch();
      return patch?.number;
    } catch (_) {
      return null;
    }
  }

  /// Non-blocking silent OTA check & download saat app startup (100% aman saat offline).
  Future<void> checkAndDownloadOtaPatchSilent() async {
    try {
      if (!_shorebird.isAvailable) return;
      final status = await _shorebird.checkForUpdate();
      if (status == UpdateStatus.outdated) {
        await _shorebird.update();
      }
    } catch (_) {}
  }

  /// Cek & unduh patch Shorebird OTA secara eksplisit dari halaman Setelan.
  Future<OtaPatchResult> checkAndDownloadOtaPatch() async {
    try {
      if (!_shorebird.isAvailable) {
        return const OtaPatchResult(
          isEngineAvailable: false,
          currentPatchNumber: null,
          restartRequired: false,
          message:
              'Mesin OTA aktif otomatis pada build hasil "shorebird release android".',
        );
      }

      final current = await _shorebird.readCurrentPatch();
      final status = await _shorebird.checkForUpdate();

      switch (status) {
        case UpdateStatus.upToDate:
          return OtaPatchResult(
            isEngineAvailable: true,
            currentPatchNumber: current?.number,
            restartRequired: false,
            message: current != null
                ? 'Patch OTA terbaru sudah aktif (Patch #${current.number}) ✓'
                : 'Aplikasi sudah versi terbaru (belum ada patch OTA baru) ✓',
          );
        case UpdateStatus.restartRequired:
          return OtaPatchResult(
            isEngineAvailable: true,
            currentPatchNumber: current?.number,
            restartRequired: true,
            message:
                'Patch OTA terbaru sudah terunduh! Tutup dan buka ulang FinTrack untuk menerapkannya.',
          );
        case UpdateStatus.outdated:
          await _shorebird.update();
          final next = await _shorebird.readNextPatch();
          return OtaPatchResult(
            isEngineAvailable: true,
            currentPatchNumber: current?.number,
            restartRequired: true,
            message:
                'Patch #${next?.number ?? 'baru'} berhasil diunduh otomatis! Tutup dan buka ulang FinTrack sekarang.',
          );
        case UpdateStatus.unavailable:
          return const OtaPatchResult(
            isEngineAvailable: false,
            currentPatchNumber: null,
            restartRequired: false,
            message: 'Layanan OTA belum tersedia pada build ini.',
          );
      }
    } catch (e) {
      return OtaPatchResult(
        isEngineAvailable: isOtaAvailable,
        currentPatchNumber: await getCurrentOtaPatchNumber(),
        restartRequired: false,
        message: 'Tidak dapat mengecek patch OTA (pastikan internet aktif): $e',
      );
    }
  }

  Future<String> getConfiguredRepo() async {
    final saved = (await _db.getSetting(_repoSettingKey))?.trim();
    if (saved == null || saved.isEmpty) {
      return defaultRepo;
    }
    return saved;
  }

  Future<void> setConfiguredRepo(String ownerRepo) async {
    await _db.setSetting(_repoSettingKey, ownerRepo.trim());
  }

  static bool isNewerVersion(String latestRaw, String currentRaw) {
    List<int> parse(String s) {
      final clean =
          s.replaceFirst(RegExp(r'^[vV]'), '').split('+').first.split('-').first;
      return clean.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    }

    final l = parse(latestRaw);
    final c = parse(currentRaw);
    final maxLen = l.length > c.length ? l.length : c.length;
    for (var i = 0; i < maxLen; i++) {
      final lv = i < l.length ? l[i] : 0;
      final cv = i < c.length ? c[i] : 0;
      if (lv > cv) return true;
      if (lv < cv) return false;
    }
    return false;
  }

  Future<AppUpdateInfo> checkGitHubRelease({String? repoOverride}) async {
    final repo = (repoOverride ?? await getConfiguredRepo()).trim();
    if (repo.isEmpty || !repo.contains('/')) {
      throw Exception(
        'Masukkan repositori GitHub (format: username/repo) terlebih dahulu untuk mengecek rilis terbaru.',
      );
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final uri = Uri.parse('https://api.github.com/repos/$repo/releases/latest');
      final req = await client.getUrl(uri);
      req.headers.set('Accept', 'application/vnd.github+json');
      req.headers.set('User-Agent', 'FinTrack/$currentVersion');
      final resp = await req.close().timeout(const Duration(seconds: 10));
      final body = await resp.transform(utf8.decoder).join();

      if (resp.statusCode == 404) {
        throw Exception('Belum ada rilis dipublikasikan di repositori "$repo".');
      }
      if (resp.statusCode != 200) {
        throw Exception('Gagal menghubungi GitHub (HTTP ${resp.statusCode}).');
      }

      final json = jsonDecode(body) as Map<String, dynamic>;
      final tag = (json['tag_name'] as String? ?? currentVersion).trim();
      final notes = (json['body'] as String? ?? '').trim();
      String? apkUrl;
      bool directApk = false;
      final assets = json['assets'] as List<dynamic>? ?? [];
      for (final a in assets) {
        final m = a as Map<String, dynamic>;
        final name = (m['name'] as String? ?? '').toLowerCase();
        if (name.endsWith('.apk')) {
          apkUrl = m['browser_download_url'] as String?;
          directApk = true;
          break;
        }
      }
      apkUrl ??= json['html_url'] as String?;

      return AppUpdateInfo(
        currentVersion: currentVersion,
        latestVersion: tag.replaceFirst(RegExp(r'^[vV]'), ''),
        hasUpdate: isNewerVersion(tag, currentVersion),
        releaseNotes: notes,
        downloadUrl: apkUrl,
        isDirectApk: directApk,
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Unduh file APK langsung ke cache lokal dengan callback progress (0.0 .. 1.0)
  /// untuk 1-Tap In-App Update via Android FileProvider!
  Future<String> downloadApkWithProgress(
    String url, {
    void Function(double progress)? onProgress,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set('User-Agent', 'FinTrack/$currentVersion');
      final resp = await req.close();
      if (resp.statusCode != 200) {
        throw Exception('Gagal mengunduh APK (HTTP ${resp.statusCode}).');
      }

      final cacheDir = await getTemporaryDirectory();
      final file = File('${cacheDir.path}/fintrack_update.apk');
      if (await file.exists()) {
        await file.delete();
      }

      final sink = file.openWrite();
      final total = resp.contentLength;
      var received = 0;

      try {
        await for (final chunk in resp) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            onProgress?.call((received / total).clamp(0.0, 1.0));
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      onProgress?.call(1.0);
      return file.path;
    } finally {
      client.close(force: true);
    }
  }
}
