import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/sync_meta_repository.dart';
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

/// Hasil unggah satu foto ke `POST /api/uploads`.
class PhotoUploadResult {
  /// URL relatif server (`/uploads/...`); null jika gagal.
  final String? url;

  /// `true` jika wajar dicoba lagi nanti (jaringan/server); `false` jika file tidak layak diunggah.
  final bool retryable;
  final String message;

  const PhotoUploadResult({
    this.url,
    this.retryable = true,
    this.message = '',
  });

  bool get ok => url != null;
}

/// Hasil tarik perubahan dari server (`GET /api/sync?since=`).
class ApiPullResult {
  final bool success;
  final String message;
  final int serverTime;
  final List<Map<String, dynamic>> kebutuhan;
  final List<Map<String, dynamic>> penerimaan;
  final List<Map<String, dynamic>> penyaluran;

  const ApiPullResult({
    required this.success,
    required this.message,
    this.serverTime = 0,
    this.kebutuhan = const [],
    this.penerimaan = const [],
    this.penyaluran = const [],
  });

  int get totalRows => kebutuhan.length + penerimaan.length + penyaluran.length;
}

/// Klien REST API mandiri PoskoSync (HTTP/HTTPS ke server Node.js + SQLite).
///
/// Default URL memakai `--dart-define=API_BASE_URL=...` atau server produksi Railway
/// (`https://aplikasi-koordinasi-kebutuhan-bantuan-bencana-production.up.railway.app`),
/// dan juga dapat diubah langsung di layar Log Sinkronisasi (mis. `http://127.0.0.1:3000`
/// untuk pengujian lokal dengan `adb reverse tcp:3000 tcp:3000`).
class ApiService extends ChangeNotifier {
  ApiService._();
  static final ApiService instance = ApiService._();

  static const String _defaultBaseUrl =
      'https://aplikasi-koordinasi-kebutuhan-bantuan-bencana-production.up.railway.app';

  static const String _envBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: _defaultBaseUrl,
  );

  static const Duration _timeout = Duration(seconds: 12);
  static const Duration _uploadTimeout = Duration(seconds: 30);

  /// Batas ukuran foto di server (PRD: maks 1 MB).
  static const int maxPhotoBytes = 1024 * 1024;

  String _baseUrl = _normalizeUrl(_envBaseUrl);
  String? _token;
  http.Client _client = http.Client();

  String get baseUrl => _baseUrl;
  String? get token => _token;
  bool get hasToken => _token != null && _token!.isNotEmpty;

  static String _normalizeUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return _defaultBaseUrl;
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

  /// Contoh: "1 penyaluran terkirim ke server." (hanya jenis yang ada isinya).
  static String _ringkasanTerkirim(int k, int r, int d) {
    final parts = [
      if (k > 0) '$k kebutuhan',
      if (r > 0) '$r penerimaan',
      if (d > 0) '$d penyaluran',
    ];
    if (parts.isEmpty) return 'Perubahan tersimpan di server.';
    return '${parts.join(', ')} terkirim ke server.';
  }

  static const _serverKey = 'server_url';
  static const _serverBuildKey = 'server_url_build';

  /// Memuat alamat server yang pernah disimpan lewat Log Sinkronisasi agar
  /// tetap dipakai setelah aplikasi ditutup (termasuk sinkron latar belakang).
  /// Diabaikan jika aplikasi di-build ulang dengan API_BASE_URL berbeda.
  void restoreSavedBaseUrl() {
    final meta = SyncMetaRepository.instance;
    final saved = meta.value(_serverKey);
    if (saved == null || saved.isEmpty) return;
    if (meta.value(_serverBuildKey) != _envBaseUrl) return;
    setBaseUrl(saved);
  }

  /// Mengganti sekaligus menyimpan alamat server.
  Future<void> saveBaseUrl(String url) async {
    setBaseUrl(url);
    final meta = SyncMetaRepository.instance;
    await meta.setValue(_serverKey, _baseUrl);
    await meta.setValue(_serverBuildKey, _envBaseUrl);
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

  /// Mengubah URL relatif server (`/uploads/x.jpg`) menjadi URL absolut.
  String absoluteUrl(String pathOrUrl) =>
      pathOrUrl.startsWith('http') ? pathOrUrl : '$_baseUrl$pathOrUrl';

  /// Header untuk memuat foto server (`GET /uploads/:filename` wajib Bearer token).
  Map<String, String> get imageHeaders =>
      hasToken ? {'Authorization': 'Bearer $_token'} : const {};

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
    final code = await registerAccountStatus(account);
    return code == 201 || code == 200 || code == 409;
  }

  /// Seperti [registerAccount] tetapi mengembalikan kode HTTP
  /// (201 = terdaftar, 409 = nomor sudah dipakai di server, null = tidak terjangkau).
  Future<int?> registerAccountStatus(PoskoAccount account) async {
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
      }
      return res.statusCode;
    } catch (_) {
      return null;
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

  /// Login ke server untuk akun yang belum ada di HP ini (mis. didaftarkan
  /// di HP lain). Mengembalikan data akun dari server, atau `null` jika gagal.
  Future<Map<String, dynamic>?> loginRemote(
    String phone,
    String passwordHash,
  ) async {
    try {
      final res = await _client
          .post(
            _uri('/api/auth/login'),
            headers: _headers(),
            body: jsonEncode({'phone': phone, 'password_hash': passwordHash}),
          )
          .timeout(_timeout);
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      _token = data['token'] as String?;
      final account = data['account'];
      return account is Map<String, dynamic> ? account : null;
    } catch (_) {
      return null;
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
    List<SyncTombstone> tombstones = const [],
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
      // Path foto lokal HP tidak berguna bagi server/perangkat lain: kirim null,
      // yang dipakai adalah `photo_url` / `foto_url` hasil unggah.
      final payload = {
        'kebutuhan': kebutuhan
            .map((e) => {...e.toMap(), 'photo_path': null})
            .toList(growable: false),
        'penerimaan': penerimaan.map((e) => e.toMap()).toList(growable: false),
        'penyaluran': penyaluran
            .map((e) => {...e.toMap(), 'foto_path': null})
            .toList(growable: false),
        'deleted': {
          for (final entity in const [
            SyncMetaRepository.entityKebutuhan,
            SyncMetaRepository.entityPenerimaan,
            SyncMetaRepository.entityPenyaluran,
          ])
            entity: tombstones
                .where((t) => t.entity == entity)
                .map((t) => t.toPayload())
                .toList(growable: false),
        },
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
        message: _ringkasanTerkirim(kCount, rCount, dCount),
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

  /// Mengunggah foto lokal ke server (`POST /api/uploads`, multipart field `file`).
  Future<PhotoUploadResult> uploadPhoto(
    PoskoAccount account,
    String localPath,
  ) async {
    if (kIsWeb) {
      return const PhotoUploadResult(
        retryable: false,
        message: 'Unggah foto dari file lokal tidak didukung di web.',
      );
    }
    try {
      final file = File(localPath);
      if (!await file.exists()) {
        return const PhotoUploadResult(
          retryable: false,
          message: 'File foto lokal tidak ditemukan.',
        );
      }
      if (await file.length() > maxPhotoBytes) {
        return const PhotoUploadResult(
          retryable: false,
          message: 'Foto lebih dari 1 MB.',
        );
      }
      if (!await ensureAuthenticated(account)) {
        return PhotoUploadResult(
          message: 'Tidak dapat terhubung ke server ($_baseUrl).',
        );
      }

      final request = http.MultipartRequest('POST', _uri('/api/uploads'))
        ..headers['Authorization'] = 'Bearer $_token'
        ..files.add(await http.MultipartFile.fromPath('file', localPath));
      final streamed = await _client.send(request).timeout(_uploadTimeout);
      final res = await http.Response.fromStream(streamed);

      if (res.statusCode == 201 || res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final url = (body['file'] as Map<String, dynamic>?)?['url'] as String?;
        if (url != null && url.isNotEmpty) {
          return PhotoUploadResult(url: url, message: 'Foto terunggah.');
        }
        return const PhotoUploadResult(message: 'Respons unggah tidak valid.');
      }
      if (res.statusCode == 401) {
        _token = null;
        return const PhotoUploadResult(message: 'Sesi token server kedaluwarsa.');
      }
      if (res.statusCode == 413 || res.statusCode == 400) {
        return PhotoUploadResult(
          retryable: false,
          message: 'Server menolak foto (status ${res.statusCode}).',
        );
      }
      return PhotoUploadResult(
        message: 'Unggah foto gagal (status ${res.statusCode}).',
      );
    } on TimeoutException {
      return const PhotoUploadResult(message: 'Unggah foto melewati batas waktu.');
    } catch (_) {
      return const PhotoUploadResult(message: 'Gagal mengunggah foto.');
    }
  }

  /// Menarik perubahan server sejak [since] (`GET /api/sync?since=`), termasuk
  /// data bertanda `deleted_at`. [since] adalah `server_time` pull sebelumnya.
  Future<ApiPullResult> pullChanges({
    required PoskoAccount account,
    required int since,
  }) async {
    if (!await ensureAuthenticated(account)) {
      return ApiPullResult(
        success: false,
        message: 'Tidak dapat terhubung ke server ($_baseUrl).',
      );
    }
    try {
      final res = await _client
          .get(
            Uri.parse('$_baseUrl/api/sync')
                .replace(queryParameters: {'since': '$since'}),
            headers: _headers(auth: true),
          )
          .timeout(_timeout);

      if (res.statusCode == 401) {
        _token = null;
        return const ApiPullResult(
          success: false,
          message: 'Sesi token server kedaluwarsa.',
        );
      }
      if (res.statusCode != 200) {
        return ApiPullResult(
          success: false,
          message: 'Tarik data: server merespons status ${res.statusCode}.',
        );
      }

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final data = (body['data'] as Map<String, dynamic>?) ?? const {};
      List<Map<String, dynamic>> rows(String key) => ((data[key] as List?) ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);

      return ApiPullResult(
        success: true,
        message: 'Tarik data server berhasil.',
        serverTime: (body['server_time'] as num?)?.toInt() ?? 0,
        kebutuhan: rows('kebutuhan'),
        penerimaan: rows('penerimaan'),
        penyaluran: rows('penyaluran'),
      );
    } on TimeoutException {
      return const ApiPullResult(
        success: false,
        message: 'Tarik data: waktu koneksi habis.',
      );
    } catch (_) {
      return const ApiPullResult(
        success: false,
        message: 'Tarik data dari server gagal.',
      );
    }
  }
}
