import 'dart:convert';
import 'dart:io';

import 'package:fintrack/core/database/app_database.dart';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.hasUpdate,
    this.releaseNotes = '',
    this.downloadUrl,
  });

  final String currentVersion;
  final String latestVersion;
  final bool hasUpdate;
  final String releaseNotes;
  final String? downloadUrl;
}

class UpdateCheckService {
  UpdateCheckService(this._db);

  final AppDatabase _db;

  static const String currentVersion = '1.1.0';
  static const String _repoSettingKey = 'github_update_repo';

  Future<String> getConfiguredRepo() async {
    return (await _db.getSetting(_repoSettingKey))?.trim() ?? '';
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
      final assets = json['assets'] as List<dynamic>? ?? [];
      for (final a in assets) {
        final m = a as Map<String, dynamic>;
        final name = (m['name'] as String? ?? '').toLowerCase();
        if (name.endsWith('.apk')) {
          apkUrl = m['browser_download_url'] as String?;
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
      );
    } finally {
      client.close(force: true);
    }
  }
}
