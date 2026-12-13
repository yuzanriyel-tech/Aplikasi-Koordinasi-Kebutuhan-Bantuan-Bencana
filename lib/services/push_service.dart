import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../data/auth_repository.dart';
import '../data/sync_meta_repository.dart';
import '../routes/app_routes.dart';
import '../state/app_state.dart';
import 'api_service.dart';
import 'notification_service.dart';

/// Handler pesan FCM saat aplikasi di background / tertutup.
/// Aturan dokumentasi: fungsi top-level, bukan anonim, dan diberi @pragma.
/// Berjalan di isolate terpisah, jadi tidak boleh mengubah UI. Notifikasinya
/// sendiri sudah ditampilkan otomatis oleh sistem Android.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('[FCM] Pesan background diterima: ${message.messageId}');
  debugPrint('[FCM] Data: ${message.data}');
}

/// Push notification dari server lewat Firebase Cloud Messaging (FCM).
///
/// Pembagian notifikasi (keputusan tim):
/// - ONLINE  -> FCM dari server: sinkronisasi berhasil (FR-20), perubahan
///   riwayat laporan tersimpan di server (FR-25), kebutuhan urgensi tinggi
///   sudah tercatat di server.
/// - OFFLINE -> tetap notifikasi lokal [NotificationService]: FR-05, FR-10,
///   FR-15, FR-30, dan sinkronisasi gagal.
///
/// Firebase hanya dipakai untuk notifikasi; data tetap di SQLite & server mandiri.
///
/// Payload `type` yang dikenali:
///   sync       -> Log Sinkronisasi (Modul C)
///   riwayat    -> Riwayat Laporan (Modul D)
///   penerimaan -> Penerimaan Bantuan (Modul D)
///   antrean    -> Antrean (Modul B)
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  /// Dipasang di MaterialApp agar bisa pindah layar tanpa BuildContext.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static const Map<String, String> _routeByType = {
    'sync': AppRoutes.syncLogs,
    'riwayat': AppRoutes.history,
    'penerimaan': AppRoutes.receiveAid,
    'antrean': AppRoutes.queue,
  };

  static const Duration _timeout = Duration(seconds: 6);

  // Getter (bukan field) agar Firebase tidak disentuh saat widget test.
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  /// Firebase Installation ID (FID) perangkat.
  final ValueNotifier<String?> installationId = ValueNotifier<String?>(null);

  /// Status izin notifikasi dari pengguna.
  final ValueNotifier<AuthorizationStatus?> authorizationStatus =
      ValueNotifier<AuthorizationStatus?>(null);

  /// `true` jika FID sudah tersimpan di server untuk akun yang sedang login.
  final ValueNotifier<bool> serverLinked = ValueNotifier<bool>(false);

  StreamSubscription<String>? _registrationSubscription;
  bool _initialized = false;
  bool _serverPushEnabled = false;
  bool _linking = false;
  String? _linkedFid;
  String? _linkedPhone;
  String? _linkedServer;
  String? _lastPhone;
  String? _pendingRoute;

  /// `true` jika server sudah pasti akan mengirim notifikasi FCM ke HP ini.
  /// Dipakai Modul C agar notifikasi sinkronisasi berhasil tidak muncul dua kali
  /// (lokal + FCM). Jika `false`, notifikasi lokal tetap dipakai sebagai cadangan.
  static const pushReadyKey = 'push_ready_for';
  static String pushReadyValue(String phone, String server) => '$phone|$server';

  bool get serverPushReady =>
      _serverPushEnabled &&
      _linkedFid != null &&
      _linkedFid == installationId.value &&
      _linkedPhone != null &&
      _linkedPhone == AuthRepository.instance.currentPhone;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    // Notifikasi lokal hasil pesan foreground: saat ditekan, buka tujuan.
    NotificationService.instance.onTap = _openType;

    _lastPhone = AuthRepository.instance.currentPhone;
    AuthRepository.instance.addListener(_onAuthChanged);
    AppState.instance.addListener(_onNetworkChanged);
    ApiService.instance.addListener(_onServerChanged);

    try {
      await _requestPermission();
      _listenRegistration(); // HARUS sebelum register()
      await _messaging.register();
      _listenMessages();

      // Setelah frame pertama, saat navigator sudah ada.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_handleInitialMessage());
      });
    } catch (e) {
      // Aplikasi tetap jalan walau FCM gagal / tanpa Google Play services (NFR-12).
      debugPrint('[FCM] Gagal inisialisasi: $e');
    }
  }

  Future<void> _requestPermission() async {
    final settings = await _messaging.requestPermission();
    authorizationStatus.value = settings.authorizationStatus;
    debugPrint('[FCM] Status izin: ${settings.authorizationStatus}');
  }

  void _listenRegistration() {
    _registrationSubscription = _messaging.onRegistered.listen(
      (String id) {
        installationId.value = id;
        debugPrint('[FCM] Firebase Installation ID: $id');
        unawaited(_linkDevice()); // FID baru/berubah -> kirim ke server
      },
      onError: (Object error) {
        debugPrint('[FCM] Gagal registrasi ke FCM: $error');
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Hubungan perangkat <-> server (POST/DELETE /api/fcm/token)
  // ---------------------------------------------------------------------------

  void _onAuthChanged() {
    final phone = AuthRepository.instance.currentPhone;
    if (phone == _lastPhone) return;
    final wasLoggedOut = _lastPhone == null;
    _lastPhone = phone;

    if (phone == null) {
      unawaited(_unlinkDevice()); // logout
      return;
    }
    unawaited(_linkDevice()); // login / nomor telepon diganti
    if (wasLoggedOut) openPendingRoute();
  }

  /// Alamat server diganti (Log Sinkronisasi → Ubah): daftarkan ulang HP ini
  /// ke server baru agar notifikasi FCM tetap sampai.
  void _onServerChanged() {
    if (_linkedServer == ApiService.instance.baseUrl) return;
    _linkedFid = null;
    _linkedPhone = null;
    _serverPushEnabled = false;
    serverLinked.value = false;
    unawaited(_linkDevice());
  }

  void _onNetworkChanged() {
    // Login saat offline -> coba hubungkan lagi begitu online.
    if (AppState.instance.isOnline && !serverPushReady) {
      unawaited(_linkDevice());
    }
  }

  Future<void> _linkDevice() async {
    final fid = installationId.value;
    final account = AuthRepository.instance.currentAccount;
    if (fid == null || account == null || _linking) return;
    if (_linkedFid == fid && _linkedPhone == account.phone) return;

    _linking = true;
    try {
      final api = ApiService.instance;
      if (!await api.ensureAuthenticated(account)) return;
      final res = await http
          .post(
            Uri.parse('${api.baseUrl}/api/fcm/token'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${api.token}',
            },
            body: jsonEncode({'fid': fid}),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        _serverPushEnabled = data['push_enabled'] == true;
        _linkedFid = fid;
        _linkedPhone = account.phone;
        _linkedServer = api.baseUrl;
        serverLinked.value = true;
        // Diingat di SQLite agar sinkron latar belakang (aplikasi tertutup)
        // tahu server akan mengirim notifikasi FCM -> tidak dobel lokal.
        unawaited(SyncMetaRepository.instance.setValue(
          pushReadyKey,
          _serverPushEnabled ? pushReadyValue(account.phone, api.baseUrl) : '',
        ));
        debugPrint('[FCM] Perangkat terhubung ke server '
            '(push server ${_serverPushEnabled ? "aktif" : "belum dikonfigurasi"})');
      }
    } catch (e) {
      debugPrint('[FCM] Gagal menghubungkan perangkat ke server: $e');
    } finally {
      _linking = false;
    }
  }

  Future<void> _unlinkDevice() async {
    final fid = _linkedFid ?? installationId.value;
    _linkedFid = null;
    _linkedPhone = null;
    serverLinked.value = false;
    unawaited(SyncMetaRepository.instance.setValue(pushReadyKey, ''));
    if (fid == null) return;
    try {
      await http
          .delete(
            Uri.parse('${ApiService.instance.baseUrl}/api/fcm/token'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'fid': fid}),
          )
          .timeout(_timeout);
    } catch (e) {
      debugPrint('[FCM] Gagal melepas perangkat dari server: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Pesan masuk & navigasi
  // ---------------------------------------------------------------------------

  void _listenMessages() {
    // Foreground: sistem tidak menampilkan notifikasi otomatis,
    // jadi ditampilkan lewat notifikasi lokal yang sudah ada.
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint('[FCM] Pesan foreground: ${message.messageId}');
      debugPrint('[FCM] Data pesan: ${message.data}');
      unawaited(NotificationService.instance.showPushMessage(
        title: message.notification?.title ?? 'PoskoSync',
        body: message.notification?.body ?? '',
        payload: message.data['type'] as String?,
        urgent: message.data['urgent'] == '1',
      ));
    });

    // Background: notifikasi ditekan.
    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageTap);
  }

  /// Terminated: aplikasi dibuka dari notifikasi saat tertutup.
  Future<void> _handleInitialMessage() async {
    final RemoteMessage? initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      _handleMessageTap(initialMessage);
    }
  }

  void _handleMessageTap(RemoteMessage message) =>
      _openType(message.data['type'] as String?);

  /// Membuka halaman sesuai `type`. Jika belum login, ditunda sampai login.
  void _openType(String? type) {
    final route = _routeByType[type];
    if (route == null) {
      debugPrint('[FCM] Notifikasi tanpa tujuan yang dikenali: $type');
      return;
    }
    if (AuthRepository.instance.currentAccount == null) {
      _pendingRoute = route;
      debugPrint('[FCM] Menunggu login untuk membuka $route');
      return;
    }
    _openOverHome(route);
  }

  /// Susun ulang tumpukan halaman menjadi Beranda -> tujuan, agar tombol
  /// kembali selalu berakhir di Beranda (bukan splash/login).
  void _openOverHome(String route) {
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    nav.pushNamedAndRemoveUntil(AppRoutes.home, (_) => false);
    if (route != AppRoutes.home) nav.pushNamed(route);
  }

  /// Membuka tujuan notifikasi yang ditekan sebelum login.
  void openPendingRoute() {
    final route = _pendingRoute;
    if (route == null) return;
    _pendingRoute = null;
    // Tunggu login_screen selesai pindah ke Beranda.
    WidgetsBinding.instance.addPostFrameCallback((_) => _openOverHome(route));
  }

  void dispose() {
    AuthRepository.instance.removeListener(_onAuthChanged);
    AppState.instance.removeListener(_onNetworkChanged);
    ApiService.instance.removeListener(_onServerChanged);
    _registrationSubscription?.cancel();
    installationId.dispose();
    authorizationStatus.dispose();
    serverLinked.dispose();
  }
}
