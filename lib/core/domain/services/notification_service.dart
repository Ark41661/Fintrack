import 'dart:convert';
import 'dart:io';

import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/core/domain/services/debt_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class NotificationPreferences {
  const NotificationPreferences({
    this.dailyReminderEnabled = true,
    this.dailyReminderHour = 20,
    this.dailyReminderMinute = 30,
    this.recurringBillsAlert = true,
    this.debtDueAlert = true,
    this.budgetAlert = true,
    this.autoCaptureEnabled = false,
  });

  final bool dailyReminderEnabled;
  final int dailyReminderHour;
  final int dailyReminderMinute;
  final bool recurringBillsAlert;
  final bool debtDueAlert;
  final bool budgetAlert;
  final bool autoCaptureEnabled;

  String get formattedTime =>
      '${dailyReminderHour.toString().padLeft(2, '0')}:${dailyReminderMinute.toString().padLeft(2, '0')}';

  NotificationPreferences copyWith({
    bool? dailyReminderEnabled,
    int? dailyReminderHour,
    int? dailyReminderMinute,
    bool? recurringBillsAlert,
    bool? debtDueAlert,
    bool? budgetAlert,
    bool? autoCaptureEnabled,
  }) {
    return NotificationPreferences(
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      dailyReminderHour: dailyReminderHour ?? this.dailyReminderHour,
      dailyReminderMinute: dailyReminderMinute ?? this.dailyReminderMinute,
      recurringBillsAlert: recurringBillsAlert ?? this.recurringBillsAlert,
      debtDueAlert: debtDueAlert ?? this.debtDueAlert,
      budgetAlert: budgetAlert ?? this.budgetAlert,
      autoCaptureEnabled: autoCaptureEnabled ?? this.autoCaptureEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'dailyReminderEnabled': dailyReminderEnabled,
        'dailyReminderHour': dailyReminderHour,
        'dailyReminderMinute': dailyReminderMinute,
        'recurringBillsAlert': recurringBillsAlert,
        'debtDueAlert': debtDueAlert,
        'budgetAlert': budgetAlert,
        'autoCaptureEnabled': autoCaptureEnabled,
      };

  static NotificationPreferences fromJson(Map<String, dynamic> m) =>
      NotificationPreferences(
        dailyReminderEnabled: m['dailyReminderEnabled'] as bool? ?? true,
        dailyReminderHour: (m['dailyReminderHour'] as num?)?.toInt() ?? 20,
        dailyReminderMinute: (m['dailyReminderMinute'] as num?)?.toInt() ?? 30,
        recurringBillsAlert: m['recurringBillsAlert'] as bool? ?? true,
        debtDueAlert: m['debtDueAlert'] as bool? ?? true,
        budgetAlert: m['budgetAlert'] as bool? ?? true,
        autoCaptureEnabled: m['autoCaptureEnabled'] as bool? ?? false,
      );
}

class NotificationService {
  NotificationService(this._db, this._debtService);

  final AppDatabase _db;
  final DebtService _debtService;

  static const _prefKey = 'notification_prefs_v1';
  static const _dailyReminderId = 1001;
  static const _testNotificationId = 1002;
  static const _debtBaseId = 2000;

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static const _channelDaily = AndroidNotificationDetails(
    'fintrack_daily_reminder',
    'Pengingat Catat Harian',
    channelDescription: 'Pengingat lembut setiap malam agar tidak lupa mencatat pengeluaran.',
    importance: Importance.high,
    priority: Priority.high,
    icon: '@mipmap/ic_launcher',
  );

  static const _channelDue = AndroidNotificationDetails(
    'fintrack_due_alerts',
    'Pengingat Jatuh Tempo',
    channelDescription: 'Pengingat jatuh tempo tagihan rutin dan hutang/piutang.',
    importance: Importance.high,
    priority: Priority.high,
    icon: '@mipmap/ic_launcher',
  );

  Future<void> initialize({void Function(String? payload)? onTap}) async {
    if (_initialized || kIsWeb) return;
    if (!Platform.isAndroid && !Platform.isIOS) return;

    try {
      tz_data.initializeTimeZones();
      // Set Indonesia default timezone WIB if local is UTC
      try {
        tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
      } catch (_) {}

      const initSettings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );

      await _plugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (resp) {
          onTap?.call(resp.payload);
        },
      );
      _initialized = true;
    } catch (_) {}
  }

  Future<bool> requestPermission() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      await initialize();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission();
      return granted ?? true;
    } catch (_) {
      return false;
    }
  }

  Future<NotificationPreferences> getPreferences() async {
    final raw = await _db.getSetting(_prefKey);
    if (raw == null || raw.isEmpty) return const NotificationPreferences();
    try {
      return NotificationPreferences.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const NotificationPreferences();
    }
  }

  Future<void> savePreferences(NotificationPreferences prefs) async {
    await _db.setSetting(_prefKey, jsonEncode(prefs.toJson()));
    await syncScheduledNotifications(prefs);
  }

  Future<void> syncScheduledNotifications([NotificationPreferences? override]) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await initialize();
      final prefs = override ?? await getPreferences();

      // 1. Daily Reminder
      await _plugin.cancel(id: _dailyReminderId);
      if (prefs.dailyReminderEnabled) {
        final now = tz.TZDateTime.now(tz.local);
        var scheduled = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day,
          prefs.dailyReminderHour,
          prefs.dailyReminderMinute,
        );
        if (!scheduled.isAfter(now)) {
          scheduled = scheduled.add(const Duration(days: 1));
        }
        await _plugin.zonedSchedule(
          id: _dailyReminderId,
          title: 'Sudah catat pengeluaran hari ini?',
          body: 'Luangkan 10 detik untuk Catat Kilat atau tandai Hari Tanpa Belanja.',
          scheduledDate: scheduled,
          notificationDetails: const NotificationDetails(android: _channelDaily),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
          payload: 'quick_record',
        );
      }

      // 2. Debt Due Date Alerts (up to 10 upcoming active debts)
      for (var i = 0; i < 10; i++) {
        await _plugin.cancel(id: _debtBaseId + i);
      }
      if (prefs.debtDueAlert) {
        final debts = await _debtService.getAllDebts();
        final now = tz.TZDateTime.now(tz.local);
        final upcoming = debts
            .where((d) => !d.isSettled && d.dueDate != null)
            .take(10)
            .toList();
        for (var i = 0; i < upcoming.length; i++) {
          final d = upcoming[i];
          final due = d.dueDate!;
          final alertTime = tz.TZDateTime(
            tz.local,
            due.year,
            due.month,
            due.day,
            9,
            0,
          );
          if (alertTime.isAfter(now)) {
            final isRecv = d.type == DebtTypes.receivable;
            await _plugin.zonedSchedule(
              id: _debtBaseId + i,
              title: isRecv
                  ? 'Jatuh Tempo Piutang: ${d.personName}'
                  : 'Jatuh Tempo Hutang: ${d.personName}',
              body: isRecv
                  ? 'Saatnya mengingatkan ${d.personName} untuk pelunasan.'
                  : 'Jangan lupa lunasi hutang ke ${d.personName} hari ini.',
              scheduledDate: alertTime,
              notificationDetails: const NotificationDetails(android: _channelDue),
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              payload: 'debts',
            );
          }
        }
      }
    } catch (_) {}
  }

  Future<void> showTestNotification() async {
    if (kIsWeb || !Platform.isAndroid) return;
    await requestPermission();
    await _plugin.show(
      id: _testNotificationId,
      title: 'Pengingat FinTrack Aktif ✓',
      body: 'Ketuk notifikasi ini kapan saja untuk langsung membuka Catat Kilat.',
      notificationDetails: const NotificationDetails(android: _channelDaily),
      payload: 'quick_record',
    );
  }
}
