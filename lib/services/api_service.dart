import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/item.dart';
import '../models/penerimaan.dart';
import '../models/penyaluran.dart';
import '../models/posko_account.dart';

class ApiSyncResult {
  final bool success;
  final int syncedKebutuhan;
  final int syncedPenerimaan;
  final int syncedPenyaluran;
  final String message;

  const ApiSyncResult({
    required this.success,
    this.syncedKebutuhan = 0,
    this.syncedPenerimaan = 0,
    this.syncedPenyaluran = 0,
    required this.message,
  });

  int get totalSynced => syncedKebutuhan + syncedPenerimaan + syncedPenyaluran;
}

/// Klien REST API mandiri PoskoSync (HTTP/HTTPS ke server Node.js + SQLite).
///
/// Default URL memakai `--dart-define=API_BASE_URL=...` atau `http://127.0.0.1:3000`
/// (langsung bekerja dengan `adb reverse tcp:3000 tcp:3000` pada HP Android USB),
/// dan juga dapat diubah langsung di layar Log Sinkronisasi.
class ApiService extends ChangeNotifier {
  ApiService._();
  static final ApiService instance = ApiService._();

  static const String _envBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:3000',
  );

  static const Duration _timeout = Duration(seconds: 6);

  String _baseUrl = _normalizeUrl(_envBaseUrl);
  String? _token;
  http.Client _client = http.Client();

  String get baseUrl => _baseUrl;
  String? get token => _token;
  bool get hasToken => _token != null && _token!.isNotEmpty;

  static String _normalizeUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'http://127.0.0.1:3000';
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  void setBaseUrl(String url) {
    final normalized = _normalizeUrl(url);
    if (_baseUrl == normalized) return;
    _baseUrl = normalized;
    _token = null;
    notifyListeners();
  }

  void clearSession() {
    _token = null;
  }

  @visibleForTesting
  void setClientForTest(http.Client client) {
    _client = client;
  }

  @visibleForTesting
  void resetClientForTest() {
    _client = http.Client();
    _token = null;
    _baseUrl = _normalizeUrl(_envBaseUrl);
  }

  Uri _uri(String path) => Uri.parse('$_baseUrl$path');

  Map<String, String> _headers({bool auth = false}) => {
        'Content-Type': 'application/json',
        if (auth && _token != null) 'Authorization': 'Bearer $_token',
      };

  /// Mengecek apakah server REST API PoskoSync aktif (`GET /api/health`).
  Future<bool> checkHealth() async {
    try {
      final res = await _client.get(_uri('/api/health')).timeout(_timeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Registrasi akun posko ke server (`POST /api/auth/register`).
  /// Mengembalikan `true` jika tersimpan di server (atau sudah ada).
  Future<bool> registerAccount(PoskoAccount account) async {
    try {
      final res = await _client
          .post(
            _uri('/api/auth/register'),
            headers: _headers(),
            body: jsonEncode({
              'name': account.name,
              'phone': account.phone,
              'password_hash': account.passwordHash,
              'posko_name': account.poskoName,
              'latitude': account.location.latitude,
              'longitude': account.location.longitude,
            }),
          )
          .timeout(_timeout);

      if (res.statusCode == 201 || res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        _token = data['token'] as String?;
        return true;
      }
      return res.statusCode == 409;
    } catch (_) {
      return false;
    }
  }

  /// Login ke server menggunakan nomor telepon & hash password (`POST /api/auth/login`).
  Future<bool> loginWithAccount(PoskoAccount account) async {
    try {
      final res = await _client
          .post(
            _uri('/api/auth/login'),
            headers: _headers(),
            body: jsonEncode({
              'phone': account.phone,
              'password_hash': account.passwordHash,
            }),
          )
          .timeout(_timeout);

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        _token = data['token'] as String?;
        return hasToken;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Memastikan klien memiliki Bearer token valid sebelum sinkronisasi.
  /// Jika akun dibuat saat offline, otomatis mendaftarkannya ke server terlebih dahulu.
  Future<bool> ensureAuthenticated(PoskoAccount account) async {
    if (hasToken) return true;
    final loggedIn = await loginWithAccount(account);
    if (loggedIn) return true;
    final registered = await registerAccount(account);
    if (registered && hasToken) return true;
    return loginWithAccount(account);
  }

  /// Memperbarui profil posko di server (`PUT /api/profile`).
  Future<bool> updateProfile(PoskoAccount account) async {
    if (!await ensureAuthenticated(account)) return false;
    try {
      final res = await _client
          .put(
            _uri('/api/profile'),
            headers: _headers(auth: true),
            body: jsonEncode({
              'name': account.name,
              'posko_name': account.poskoName,
              'phone': account.phone,
              'latitude': account.location.latitude,
              'longitude': account.location.longitude,
            }),
          )
          .timeout(_timeout);

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data['token'] is String) {
          _token = data['token'] as String;
        }
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Mengirim batch data lokal yang belum tersinkron ke server (`POST /api/sync`).
  /// Server menerapkan anti-duplikasi berdasarkan `client_id` + `updated_at`.
  Future<ApiSyncResult> syncBatch({
    required PoskoAccount account,
    required List<Item> kebutuhan,
    required List<PenerimaanBantuan> penerimaan,
    required List<Penyaluran> penyaluran,
  }) async {
    final authed = await ensureAuthenticated(account);
    if (!authed) {
      return ApiSyncResult(
        success: false,
        message:
            'Tidak dapat terhubung ke server ($_baseUrl). Pastikan backend aktif atau cek alamat server.',
      );
    }

    try {
      final payload = {
        'kebutuhan': kebutuhan.map((e) => e.toMap()).toList(growable: false),
        'penerimaan': penerimaan.map((e) => e.toMap()).toList(growable: false),
        'penyaluran': penyaluran.map((e) => e.toMap()).toList(growable: false),
      };

      final res = await _client
          .post(
            _uri('/api/sync'),
            headers: _headers(auth: true),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);

      if (res.statusCode == 401) {
        _token = null;
        return const ApiSyncResult(
          success: false,
          message: 'Sesi token server kedaluwarsa. Coba sinkronkan ulang.',
        );
      }

      if (res.statusCode != 200) {
        return ApiSyncResult(
          success: false,
          message: 'Server merespons status ${res.statusCode}.',
        );
      }

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final summary = (body['summary'] as Map<String, dynamic>?) ?? const {};
      final kCount = (summary['kebutuhan'] as num?)?.toInt() ?? kebutuhan.length;
      final rCount =
          (summary['penerimaan'] as num?)?.toInt() ?? penerimaan.length;
      final dCount =
          (summary['penyaluran'] as num?)?.toInt() ?? penyaluran.length;

      return ApiSyncResult(
        success: true,
        syncedKebutuhan: kCount,
        syncedPenerimaan: rCount,
        syncedPenyaluran: dCount,
        message:
            'Sinkronisasi server berhasil ($kCount kebutuhan, $rCount penerimaan, $dCount penyaluran).',
      );
    } on TimeoutException {
      return ApiSyncResult(
        success: false,
        message: 'Waktu koneksi ke server ($_baseUrl) habis (timeout).',
      );
    } catch (_) {
      return ApiSyncResult(
        success: false,
        message:
            'Gagal menghubungi server ($_baseUrl). Data tetap aman di antrean lokal.',
      );
    }
  }
}
