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

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('[FCM] Pesan background diterima: ${message.messageId}');
  debugPrint('[FCM] Data: ${message.data}');
}

class PushService {
  PushService._();
  static final PushService instance = PushService._();

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static const Map<String, String> _routeByType = {
    'sync': AppRoutes.syncLogs,
    'riwayat': AppRoutes.history,
    'penerimaan': AppRoutes.receiveAid,
    'antrean': AppRoutes.queue,
  };

  static const Duration _timeout = Duration(seconds: 6);

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  final ValueNotifier<String?> installationId = ValueNotifier<String?>(null);

  final ValueNotifier<AuthorizationStatus?> authorizationStatus =
      ValueNotifier<AuthorizationStatus?>(null);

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

    NotificationService.instance.onTap = _openType;

    _lastPhone = AuthRepository.instance.currentPhone;
    AuthRepository.instance.addListener(_onAuthChanged);
    AppState.instance.addListener(_onNetworkChanged);
    ApiService.instance.addListener(_onServerChanged);

    try {
      await _requestPermission();
      _listenRegistration();
      await _messaging.register();
      _listenMessages();

      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_handleInitialMessage());
      });
    } catch (e) {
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
        unawaited(_linkDevice());
      },
      onError: (Object error) {
        debugPrint('[FCM] Gagal registrasi ke FCM: $error');
      },
    );
  }

  void _onAuthChanged() {
    final phone = AuthRepository.instance.currentPhone;
    if (phone == _lastPhone) return;
    final wasLoggedOut = _lastPhone == null;
    _lastPhone = phone;

    if (phone == null) {
      unawaited(_unlinkDevice());
      return;
    }
    unawaited(_linkDevice());
    if (wasLoggedOut) openPendingRoute();
  }

  void _onServerChanged() {
    if (_linkedServer == ApiService.instance.baseUrl) return;
    _linkedFid = null;
    _linkedPhone = null;
    _serverPushEnabled = false;
    serverLinked.value = false;
    unawaited(_linkDevice());
  }

  void _onNetworkChanged() {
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

  void _listenMessages() {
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

    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageTap);
  }

  Future<void> _handleInitialMessage() async {
    final RemoteMessage? initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      _handleMessageTap(initialMessage);
    }
  }

  void _handleMessageTap(RemoteMessage message) =>
      _openType(message.data['type'] as String?);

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

  void _openOverHome(String route) {
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    nav.pushNamedAndRemoveUntil(AppRoutes.home, (_) => false);
    if (route != AppRoutes.home) nav.pushNamed(route);
  }

  void openPendingRoute() {
    final route = _pendingRoute;
    if (route == null) return;
    _pendingRoute = null;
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
