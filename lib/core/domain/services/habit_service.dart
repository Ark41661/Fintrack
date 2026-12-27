import 'dart:convert';

import 'package:fintrack/core/database/app_database.dart';

class UserProfileData {
  const UserProfileData({
    required this.name,
    required this.avatarColorHex,
    required this.paydayOfMonth,
    required this.savingsTargetPct,
    this.avatarEmoji,
    this.photoPath,
    this.tagline = '',
  });

  final String name;
  final int avatarColorHex;
  final int paydayOfMonth;
  final int savingsTargetPct;
  final String? avatarEmoji;
  final String? photoPath;
  final String tagline;

  UserProfileData copyWith({
    String? name,
    int? avatarColorHex,
    int? paydayOfMonth,
    int? savingsTargetPct,
    String? avatarEmoji,
    bool clearEmoji = false,
    String? photoPath,
    bool clearPhoto = false,
    String? tagline,
  }) {
    return UserProfileData(
      name: name ?? this.name,
      avatarColorHex: avatarColorHex ?? this.avatarColorHex,
      paydayOfMonth: paydayOfMonth ?? this.paydayOfMonth,
      savingsTargetPct: savingsTargetPct ?? this.savingsTargetPct,
      avatarEmoji: clearEmoji ? null : (avatarEmoji ?? this.avatarEmoji),
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
      tagline: tagline ?? this.tagline,
    );
  }
}

class HabitStatus {
  const HabitStatus({
    required this.currentStreak,
    required this.loggedToday,
    required this.markedNoSpendToday,
    required this.totalNoSpendDays,
    required this.totalTransactions,
  });

  final int currentStreak;
  final bool loggedToday;
  final bool markedNoSpendToday;
  final int totalNoSpendDays;
  final int totalTransactions;

  bool get needsCheckInToday => !loggedToday && !markedNoSpendToday;
}

class HabitService {
  HabitService(this._db);

  final AppDatabase _db;

  static const _noSpendKey = 'no_spend_days_v1';
  static const _profileMetaKey = 'profile_meta_v1';

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // --- Profile Metadata ---

  Future<UserProfileData> getUserProfile() async {
    final name = (await _db.getSetting('profile_name'))?.trim();
    final rawMeta = await _db.getSetting(_profileMetaKey);
    int colorHex = 0xFF059669;
    int payday = 25;
    int savingsTarget = 20;
    String? emoji;
    String? photoPath;
    String tagline = '';

    if (rawMeta != null && rawMeta.isNotEmpty) {
      try {
        final m = jsonDecode(rawMeta) as Map<String, dynamic>;
        colorHex = (m['avatarColorHex'] as num?)?.toInt() ?? colorHex;
        payday = (m['paydayOfMonth'] as num?)?.toInt() ?? payday;
        savingsTarget = (m['savingsTargetPct'] as num?)?.toInt() ?? savingsTarget;
        emoji = m['avatarEmoji'] as String?;
        photoPath = m['photoPath'] as String?;
        tagline = m['tagline'] as String? ?? '';
      } catch (_) {}
    }

    return UserProfileData(
      name: (name != null && name.isNotEmpty) ? name : 'Pengguna',
      avatarColorHex: colorHex,
      paydayOfMonth: payday.clamp(1, 28),
      savingsTargetPct: savingsTarget.clamp(5, 80),
      avatarEmoji: emoji,
      photoPath: photoPath,
      tagline: tagline,
    );
  }

  Future<void> saveUserProfile(UserProfileData profile) async {
    await _db.setSetting(
      'profile_name',
      profile.name.trim().isEmpty ? 'Pengguna' : profile.name.trim(),
    );
    await _db.setSetting(
      _profileMetaKey,
      jsonEncode({
        'avatarColorHex': profile.avatarColorHex,
        'paydayOfMonth': profile.paydayOfMonth.clamp(1, 28),
        'savingsTargetPct': profile.savingsTargetPct.clamp(5, 80),
        'avatarEmoji': profile.avatarEmoji,
        'photoPath': profile.photoPath,
        'tagline': profile.tagline.trim(),
      }),
    );
  }

  // --- No-Spend Days & Logging Streak ---

  Future<Set<String>> getNoSpendDays() async {
    final raw = await _db.getSetting(_noSpendKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => e.toString()).toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> markNoSpendDay(DateTime date) async {
    final days = await getNoSpendDays();
    days.add(dayKey(date));
    await _db.setSetting(_noSpendKey, jsonEncode(days.toList()..sort()));
  }

  Future<void> unmarkNoSpendDay(DateTime date) async {
    final days = await getNoSpendDays();
    days.remove(dayKey(date));
    await _db.setSetting(_noSpendKey, jsonEncode(days.toList()..sort()));
  }

  Future<HabitStatus> getHabitStatus({DateTime? nowOverride}) async {
    final now = nowOverride ?? DateTime.now();
    final todayStr = dayKey(now);
    final txs = await _db.getAllTransactions();
    final noSpendDays = await getNoSpendDays();

    final txDays = <String>{};
    for (final tx in txs) {
      txDays.add(dayKey(tx.date));
    }

    final activeDays = <String>{...txDays, ...noSpendDays};
    final loggedToday = txDays.contains(todayStr);
    final markedNoSpendToday = noSpendDays.contains(todayStr);

    // Calculate consecutive streak ending today (or yesterday if today not yet logged)
    var streak = 0;
    var cursor = DateTime(now.year, now.month, now.day);
    if (!activeDays.contains(dayKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    while (activeDays.contains(dayKey(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    return HabitStatus(
      currentStreak: streak,
      loggedToday: loggedToday,
      markedNoSpendToday: markedNoSpendToday,
      totalNoSpendDays: noSpendDays.length,
      totalTransactions: txs.length,
    );
  }
}
