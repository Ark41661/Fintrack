import 'dart:convert';
import 'dart:io';

import 'package:fintrack/core/domain/models/enums.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class CapturedNotificationDraft {
  const CapturedNotificationDraft({
    required this.id,
    required this.packageName,
    required this.sourceLabel,
    required this.title,
    required this.body,
    required this.amount,
    required this.type,
    required this.suggestedNote,
    required this.timestampMs,
  });

  final String id;
  final String packageName;
  final String sourceLabel;
  final String title;
  final String body;
  final double amount;
  final String type;
  final String suggestedNote;
  final int timestampMs;

  DateTime get timestamp => DateTime.fromMillisecondsSinceEpoch(timestampMs);

  String toSmartInputText() {
    final sign = type == TransactionTypes.income ? '+' : '';
    final amtStr = amount.round().toString();
    return '$suggestedNote $sign$amtStr $sourceLabel';
  }
}

class NativeBridgeService {
  static const _channel = MethodChannel('com.fintrack.fintrack/native');

  /// Parse teks notifikasi bank/e-wallet Indonesia (100% offline & unit-testable!).
  static CapturedNotificationDraft? parseBankNotification({
    required String id,
    required String packageName,
    required String title,
    required String body,
    required int timestampMs,
  }) {
    final combined = '$title $body'.trim();
    if (combined.isEmpty) return null;

    // Cari nominal Rupiah (Rp 25.000, Rp25.000,00, IDR 150,000, Rp 1.250.000)
    final amtRegex = RegExp(
      r'(?:rp\.?|idr)\s*([0-9][0-9.,]{2,})',
      caseSensitive: false,
    );
    final match = amtRegex.firstMatch(combined);
    if (match == null) return null;

    final amount = _parseIndonesianMoney(match.group(1)!);
    if (amount == null || amount < 500) return null;

    final lower = combined.toLowerCase();
    final isIncome = _isIncomeNotification(lower);
    final source = sourceLabelForPackage(packageName, combined);
    final merchant = _extractMerchant(title, body, source);

    return CapturedNotificationDraft(
      id: id,
      packageName: packageName,
      sourceLabel: source,
      title: title,
      body: body,
      amount: amount,
      type: isIncome ? TransactionTypes.income : TransactionTypes.expense,
      suggestedNote: merchant,
      timestampMs: timestampMs,
    );
  }

  static double? _parseIndonesianMoney(String raw) {
    var cleaned = raw.trim();
    // Strip trailing decimals like ,00 or .00
    cleaned = cleaned.replaceAll(RegExp(r'[.,]00$'), '');
    final digits = cleaned.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;
    return double.tryParse(digits);
  }

  static bool _isIncomeNotification(String lower) {
    const incomeCues = [
      'dana masuk',
      'uang masuk',
      'terima dana',
      'menerima',
      'transfer masuk',
      'berhasil diterima',
      'kredit',
      'credited',
      'top up berhasil',
      'cashback',
      'received',
    ];
    for (final cue in incomeCues) {
      if (lower.contains(cue)) return true;
    }
    return false;
  }

  static String sourceLabelForPackage(String pkg, String text) {
    final p = pkg.toLowerCase();
    if (p.contains('bca')) return 'BCA';
    if (p.contains('mandiri') || p.contains('livin')) return 'Mandiri';
    if (p.contains('bri')) return 'BRI';
    if (p.contains('bni') || p.contains('wondr')) return 'BNI';
    if (p.contains('seabank')) return 'SeaBank';
    if (p.contains('jago')) return 'Jago';
    if (p.contains('blu')) return 'Blu';
    if (p.contains('gojek') || p.contains('gopay')) return 'GoPay';
    if (p.contains('ovo')) return 'OVO';
    if (p.contains('dana')) return 'DANA';
    if (p.contains('shopee')) return 'ShopeePay';
    if (p.contains('flip')) return 'Flip';
    final l = text.toLowerCase();
    if (l.contains('qris')) return 'QRIS';
    return 'Bank';
  }

  static String _extractMerchant(String title, String body, String source) {
    // Pattern umum: "ke MERCHANT", "di MERCHANT", "at MERCHANT", "pada MERCHANT"
    final m = RegExp(
      r'(?:di|ke|at|pada|merchant)\s+([A-Za-z0-9][A-Za-z0-9 &\-.]{2,28})',
      caseSensitive: false,
    ).firstMatch(body);
    if (m != null) {
      final candidate = m.group(1)!.trim().replaceAll(RegExp(r'[.,;:]+$'), '');
      if (candidate.isNotEmpty && !candidate.toLowerCase().startsWith('rp')) {
        return candidate;
      }
    }
    if (title.trim().isNotEmpty && title.trim().length <= 32) {
      return title.trim();
    }
    return 'Transaksi $source';
  }

  // --- Platform Channel Methods (safe no-op on non-Android / unit tests) ---

  Future<bool> isNotificationListenerEnabled() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>('isNotificationListenerEnabled');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openNotificationListenerSettings() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openNotificationListenerSettings');
    } catch (_) {}
  }

  Future<void> openAppDetailsSettings() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openAppDetailsSettings');
    } catch (_) {}
  }

  Future<void> setPrivacyScreenEnabled(bool enabled) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('setPrivacyScreenEnabled', {'enabled': enabled});
    } catch (_) {}
  }

  Future<bool> installApk(String filePath) async {
    if (kIsWeb || !Platform.isAndroid) return false;
    final res = await _channel.invokeMethod<bool>('installApk', {'filePath': filePath});
    return res ?? false;
  }

  Future<void> setAutoCaptureEnabled(bool enabled) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('setAutoCaptureEnabled', {'enabled': enabled});
    } catch (_) {}
  }

  Future<List<CapturedNotificationDraft>> getPendingCapturedDrafts() async {
    if (kIsWeb || !Platform.isAndroid) return [];
    try {
      final raw = await _channel.invokeMethod<String>('getPendingDrafts');
      if (raw == null || raw.isEmpty) return [];
      final list = jsonDecode(raw) as List<dynamic>;
      final drafts = <CapturedNotificationDraft>[];
      for (final item in list) {
        final m = item as Map<String, dynamic>;
        final parsed = parseBankNotification(
          id: m['id']?.toString() ?? '',
          packageName: m['pkg']?.toString() ?? '',
          title: m['title']?.toString() ?? '',
          body: m['body']?.toString() ?? '',
          timestampMs: (m['ts'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        );
        if (parsed != null) drafts.add(parsed);
      }
      drafts.sort((a, b) => b.timestampMs.compareTo(a.timestampMs));
      return drafts;
    } catch (_) {
      return [];
    }
  }

  Future<void> removeDraft(String id) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('removeDraft', {'id': id});
    } catch (_) {}
  }

  Future<void> clearAllDrafts() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('clearAllDrafts');
    } catch (_) {}
  }

  Future<String?> consumeLaunchAction() async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('consumeLaunchAction');
    } catch (_) {
      return null;
    }
  }
}
