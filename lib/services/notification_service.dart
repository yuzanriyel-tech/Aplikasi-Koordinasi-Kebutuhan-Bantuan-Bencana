import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Layanan notifikasi lokal bersama (shared service) untuk seluruh modul PoskoSync:
/// - Modul Dasar (FR-05): akun dibuat / profil diperbarui
/// - Modul A (FR-10): kebutuhan berhasil disimpan ke SQLite lokal
/// - Modul B (FR-15): pengingat data masih mengantre untuk disinkronkan
/// - Modul C (FR-20): hasil sinkronisasi otomatis / gagal
/// - Modul D (FR-26): laporan diperbarui / dihapus / bantuan diterima
/// - Modul E (FR-31): peringatan kritis jumlah penyaluran melebihi sisa stok
///
/// Seluruh pemanggilan dibungkus `try/catch` agar aplikasi tetap berjalan lancar
/// jika izin notifikasi ditolak pengguna atau dijalankan pada lingkungan test (NFR-12).
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const _generalChannelId = 'poskosync_general';
  static const _generalChannelName = 'Notifikasi PoskoSync';
  static const _generalChannelDesc =
      'Konfirmasi penyimpanan data, antrean offline, sinkronisasi, dan laporan.';

  static const _criticalChannelId = 'poskosync_critical';
  static const _criticalChannelName = 'Peringatan Kritis Stok Posko';
  static const _criticalChannelDesc =
      'Peringatan kritis saat jumlah penyaluran melebihi sisa stok posko.';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  int _nextId = 100;

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings();
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      );

      await _plugin.initialize(settings: settings);

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();

      _initialized = true;
    } catch (_) {
      // Abaikan secara aman jika platform tidak mendukung / izin ditolak (NFR-12).
    }
  }

  Future<void> _show({
    required String title,
    required String body,
    bool critical = false,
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
        importance: critical ? Importance.max : Importance.defaultImportance,
        priority: critical ? Priority.high : Priority.defaultPriority,
        color: critical ? const Color(0xFFD32F2F) : const Color(0xFF2E7D32),
      );

      const darwinDetails = DarwinNotificationDetails();
      final details = NotificationDetails(
        android: androidDetails,
        iOS: darwinDetails,
      );

      await _plugin.show(
        id: _nextId++,
        title: title,
        body: body,
        notificationDetails: details,
      );
    } catch (_) {
      // Tetap aman tanpa crash jika notifikasi tidak tersedia.
    }
  }

  /// FR-05 (Modul Dasar): registrasi akun atau pembaruan profil posko.
  Future<void> showAccountNotification({
    required String title,
    required String body,
  }) =>
      _show(title: title, body: body);

  /// FR-10 (Modul A): kebutuhan bantuan berhasil disimpan ke perangkat.
  Future<void> showNeedSavedNotification({
    required String itemName,
    required String qtyUnit,
  }) =>
      _show(
        title: 'Kebutuhan Disimpan Lokal',
        body: '$itemName ($qtyUnit) berhasil disimpan ke database perangkat.',
      );

  /// FR-15 (Modul B): pengingat masih ada data menunggu sinkronisasi.
  Future<void> showQueueReminderNotification(int pendingCount) {
    if (pendingCount <= 0) return Future.value();
    return _show(
      title: 'Antrean Sinkronisasi Offline',
      body:
          'Ada $pendingCount data kebutuhan yang menunggu koneksi internet untuk dikirim ke server.',
    );
  }

  /// FR-20 (Modul C): hasil sinkronisasi otomatis / manual.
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
                : 'Gagal mengirim data ke server. Coba lagi saat koneksi stabil.'),
        critical: !success,
      );

  /// FR-26 (Modul D): riwayat laporan diperbarui/dihapus atau penerimaan bantuan dicatat.
  Future<void> showReportOrReceiveNotification({
    required String title,
    required String body,
  }) =>
      _show(title: title, body: body);

  /// Modul E: penyaluran bantuan kepada warga berhasil dicatat atau diperbarui.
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

  /// FR-31 (Modul E): peringatan kritis saat sisa stok turun ke ambang kritis (<= 20% atau <= 5).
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

  /// FR-31 (Modul E): peringatan kritis jika penyaluran melebihi sisa stok.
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
