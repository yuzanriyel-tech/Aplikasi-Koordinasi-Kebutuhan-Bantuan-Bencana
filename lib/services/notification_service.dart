import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const _generalChannelId = 'poskosync_info';
  static const _generalChannelName = 'Notifikasi PoskoSync';
  static const _generalChannelDesc =
      'Konfirmasi penyimpanan data, antrean offline, sinkronisasi, dan laporan.';

  static const pushChannelId = 'poskosync_push';
  static const _pushChannelName = 'Notifikasi Server PoskoSync';
  static const _pushChannelDesc =
      'Konfirmasi dari server: sinkronisasi berhasil & laporan tersimpan.';

  static const _criticalChannelId = 'poskosync_critical';
  static const _criticalChannelName = 'Peringatan Kritis Stok Posko';
  static const _criticalChannelDesc =
      'Peringatan kritis saat jumlah penyaluran melebihi sisa stok posko.';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  int _nextId = 100;

  static const _needSavedId = 10;
  static const _queueReminderId = 11;
  static const _syncFailedId = 12;

  void Function(String? payload)? onTap;

  Future<void> init({bool requestPermission = true}) async {
    if (_initialized || kIsWeb) return;
    try {
      const androidSettings =
          AndroidInitializationSettings('@drawable/ic_stat_poskosync');
      const darwinSettings = DarwinInitializationSettings();
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      );

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) =>
            onTap?.call(response.payload),
      );

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (requestPermission) {
        try {
          await androidPlugin?.requestNotificationsPermission();
        } catch (_) {}
      }

      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          pushChannelId,
          _pushChannelName,
          description: _pushChannelDesc,
          importance: Importance.high,
        ),
      );
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _generalChannelId,
          _generalChannelName,
          description: _generalChannelDesc,
          importance: Importance.high,
        ),
      );
      try {
        await androidPlugin?.deleteNotificationChannel(
            channelId: 'poskosync_general');
      } catch (_) {}
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _criticalChannelId,
          _criticalChannelName,
          description: _criticalChannelDesc,
          importance: Importance.max,
        ),
      );

      _initialized = true;
    } catch (_) {
    }
  }

  Future<void> _show({
    required String title,
    required String body,
    bool critical = false,
    String? payload,
    int? id,
    bool alertOnce = false,
  }) async {
    if (kIsWeb) return;
    if (!_initialized) {
      await init();
    }
    if (!_initialized) return;

    try {
      final androidDetails = AndroidNotificationDetails(
        critical ? _criticalChannelId : _generalChannelId,
        critical ? _criticalChannelName : _generalChannelName,
        channelDescription:
            critical ? _criticalChannelDesc : _generalChannelDesc,
        importance: critical ? Importance.max : Importance.high,
        priority: Priority.high,
        color: critical ? const Color(0xFFD32F2F) : const Color(0xFF2E7D32),
        onlyAlertOnce: alertOnce,
      );

      const darwinDetails = DarwinNotificationDetails();
      final details = NotificationDetails(
        android: androidDetails,
        iOS: darwinDetails,
      );

      await _plugin.show(
        id: id ?? _nextId++,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payload,
      );
    } catch (_) {
    }
  }

  Future<void> showPushMessage({
    required String title,
    required String body,
    String? payload,
    bool urgent = false,
  }) =>
      _show(title: title, body: body, payload: payload, critical: urgent);

  Future<void> showAccountNotification({
    required String title,
    required String body,
  }) =>
      _show(title: title, body: body);

  Future<void> showNeedSavedNotification({
    required String itemName,
    required String qtyUnit,
  }) =>
      _show(
        title: 'Kebutuhan Disimpan Lokal',
        body: '$itemName ($qtyUnit) berhasil disimpan ke database perangkat.',
        id: _needSavedId,
      );

  Future<void> showQueueReminderNotification(int pendingCount) {
    if (pendingCount <= 0) return Future.value();
    return _show(
      title: 'Antrean Sinkronisasi Offline',
      body:
          'Ada $pendingCount data kebutuhan yang menunggu koneksi internet untuk dikirim ke server.',
      id: _queueReminderId,
    );
  }

  Future<void> showSyncResultNotification({
    required bool success,
    required int syncedCount,
    String? customMessage,
  }) =>
      _show(
        title: success ? 'Sinkronisasi Berhasil' : 'Sinkronisasi Tertunda',
        body: customMessage ??
            (success
                ? '$syncedCount data posko berhasil dikirim ke server.'
                : 'Gagal mengirim data ke server. Aplikasi mencoba lagi otomatis.'),
        critical: !success,
        id: success ? null : _syncFailedId,
        alertOnce: !success,
      );

  Future<void> clearAfterSuccessfulSync({required bool queueEmpty}) async {
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.cancel(id: _syncFailedId);
      if (queueEmpty) await _plugin.cancel(id: _queueReminderId);
    } catch (_) {}
  }

  Future<void> showReportOrReceiveNotification({
    required String title,
    required String body,
  }) =>
      _show(title: title, body: body);

  Future<void> showDistributionSavedNotification({
    required String recipientName,
    required String itemName,
    required int quantity,
    required String unit,
  }) =>
      _show(
        title: 'Penyaluran Tercatat',
        body:
            '$itemName ($quantity $unit) untuk $recipientName berhasil dicatat.',
      );

  Future<void> showLowStockCriticalNotification({
    required String itemName,
    required int remaining,
    required int totalReceived,
    required String unit,
  }) =>
      _show(
        title: 'Peringatan Stok Kritis',
        body:
            'Stok $itemName tersisa $remaining dari $totalReceived $unit. Segera ajukan kebutuhan tambahan.',
        critical: true,
      );

  Future<void> showCriticalStockAlert({
    required String itemName,
    required int requested,
    required int remaining,
    required String unit,
  }) =>
      _show(
        title: 'Peringatan Kritis: Stok Tidak Cukup',
        body:
            'Penyaluran $itemName sebanyak $requested $unit melebihi sisa stok posko ($remaining $unit).',
        critical: true,
      );
}
