import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/posko_account.dart';
import '../models/posko_location.dart';
import '../services/api_service.dart';
import 'local_data_owner.dart';
import 'posko_database.dart';

/// Repositori autentikasi & profil posko (Modul Dasar — FR-01 s.d. FR-05).
/// Password disimpan sebagai hash SHA-256 di tabel `accounts` SQLite (NFR-08).
class AuthRepository extends ChangeNotifier {
  AuthRepository._() {
    _accounts[_demoPhone] = _defaultDemoAccount();
  }

  static final AuthRepository instance = AuthRepository._();

  static const _demoPhone = '081234567890';
  static const _demoPassword = 'password123';

  static String hashPassword(String rawPassword) =>
      sha256.convert(utf8.encode(rawPassword)).toString();

  static PoskoAccount _defaultDemoAccount() {
    final now = DateTime(2026, 10, 9, 8, 0);
    return PoskoAccount(
      phone: _demoPhone,
      name: 'Koordinator Demo',
      poskoName: 'Posko Demo',
      passwordHash: hashPassword(_demoPassword),
      location: PoskoLocation.fallback,
      createdAt: now,
      updatedAt: now,
    );
  }

  final Map<String, PoskoAccount> _accounts = {};
  PoskoAccount? _current;
  bool _loaded = false;

  PoskoAccount? get currentAccount => _current;
  PoskoAccount get activeOrDemoAccount =>
      _current ?? _accounts[_demoPhone] ?? _defaultDemoAccount();
  String? get currentPoskoName => _current?.poskoName;
  String? get currentCoordinatorName => _current?.name;
  String? get currentPhone => _current?.phone;
  PoskoLocation get currentLocation =>
      _current?.location ?? PoskoLocation.fallback;

  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;

    final rows = await db.query('accounts');
    if (rows.isEmpty) {
      final demo = _defaultDemoAccount();
      _accounts[demo.phone] = demo;
      await db.insert(
        'accounts',
        demo.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } else {
      _accounts.clear();
      for (final row in rows) {
        final acc = PoskoAccount.fromMap(row);
        _accounts[acc.phone] = acc;
      }
      if (!_accounts.containsKey(_demoPhone)) {
        final demo = _defaultDemoAccount();
        _accounts[demo.phone] = demo;
        await db.insert(
          'accounts',
          demo.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    }
    await _restoreSession(db);
    notifyListeners();
  }

  bool isRegistered(String phone) => _accounts.containsKey(phone.trim());

  // --- Sesi login tersimpan: tidak perlu login ulang tiap buka aplikasi ---
  static const _sessionKey = 'session_phone';

  Future<void> _restoreSession(Database db) async {
    final rows = await db.query(
      'sync_meta',
      where: 'key = ?',
      whereArgs: [_sessionKey],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final account = _accounts[rows.first['value'] as String];
    if (account == null) return;
    _current = account;
    unawaited(ApiService.instance.loginWithAccount(account));
  }

  Future<void> _saveSession(String? phone) async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    if (phone == null) {
      await db.delete('sync_meta', where: 'key = ?', whereArgs: [_sessionKey]);
    } else {
      await db.insert(
        'sync_meta',
        {'key': _sessionKey, 'value': phone},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  bool login(String phone, String password) {
    final account = _accounts[phone.trim()];
    if (account == null || account.passwordHash != hashPassword(password)) {
      return false;
    }
    _current = account;
    unawaited(ApiService.instance.loginWithAccount(account));
    unawaited(_saveSession(account.phone));
    notifyListeners();
    return true;
  }

  /// Login lewat server untuk akun yang belum ada di HP ini (FR-02 di
  /// perangkat kedua). Akun lalu disimpan di HP agar berikutnya bisa login
  /// walau offline. Mengembalikan `false` jika server menolak/tidak terjangkau.
  Future<bool> loginOnline(String phone, String password) async {
    final cleanPhone = phone.trim();
    final hash = hashPassword(password);
    final data = await ApiService.instance.loginRemote(cleanPhone, hash);
    if (data == null) return false;

    final now = DateTime.now();
    DateTime waktu(dynamic v) =>
        v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : now;
    final account = PoskoAccount(
      phone: (data['phone'] as String?) ?? cleanPhone,
      name: (data['name'] as String?) ?? '',
      poskoName: (data['posko_name'] as String?) ?? '',
      passwordHash: hash,
      location: PoskoLocation(
        (data['latitude'] as num?)?.toDouble() ??
            PoskoLocation.fallback.latitude,
        (data['longitude'] as num?)?.toDouble() ??
            PoskoLocation.fallback.longitude,
      ),
      createdAt: waktu(data['created_at']),
      updatedAt: waktu(data['updated_at']),
    );
    _accounts[account.phone] = account;
    _current = account;
    unawaited(_upsertAccount(account));
    unawaited(_saveSession(account.phone));
    notifyListeners();
    return true;
  }

  void logout() {
    _current = null;
    ApiService.instance.clearSession();
    unawaited(_saveSession(null));
    notifyListeners();
  }

  void register({
    required String name,
    required String phone,
    required String password,
    required String poskoName,
    required PoskoLocation location,
  }) {
    final cleanPhone = phone.trim();
    final now = DateTime.now();
    final account = PoskoAccount(
      phone: cleanPhone,
      name: name.trim(),
      poskoName: poskoName.trim(),
      passwordHash: hashPassword(password),
      location: location,
      createdAt: now,
      updatedAt: now,
    );
    _accounts[cleanPhone] = account;
    unawaited(_upsertAccount(account));
    unawaited(ApiService.instance.registerAccount(account));
    notifyListeners();
  }

  /// Registrasi dengan cek ke server lebih dulu bila [online]
  /// (mencegah nomor yang sudah terdaftar di HP lain didaftarkan ulang).
  /// Mengembalikan `false` jika nomor sudah terdaftar di server.
  Future<bool> registerWithServerCheck({
    required String name,
    required String phone,
    required String password,
    required String poskoName,
    required PoskoLocation location,
    required bool online,
  }) async {
    final cleanPhone = phone.trim();
    final now = DateTime.now();
    final account = PoskoAccount(
      phone: cleanPhone,
      name: name.trim(),
      poskoName: poskoName.trim(),
      passwordHash: hashPassword(password),
      location: location,
      createdAt: now,
      updatedAt: now,
    );
    if (online) {
      final code = await ApiService.instance.registerAccountStatus(account);
      if (code == 409) return false;
      // code null (server tidak terjangkau): tetap simpan lokal, didaftarkan
      // otomatis ke server saat sinkronisasi berikutnya.
    } else {
      unawaited(ApiService.instance.registerAccount(account));
    }
    _accounts[cleanPhone] = account;
    unawaited(_upsertAccount(account));
    notifyListeners();
    return true;
  }

  /// Memperbarui profil posko yang sedang login (FR-03).
  /// Mengembalikan `false` jika nomor telepon baru sudah digunakan akun lain.
  bool updateProfile({
    required String name,
    required String poskoName,
    required String phone,
    required PoskoLocation location,
  }) {
    final current = _current ?? _accounts[_demoPhone];
    if (current == null) return false;

    final cleanPhone = phone.trim();
    if (cleanPhone != current.phone && _accounts.containsKey(cleanPhone)) {
      return false;
    }

    final updated = current.copyWith(
      name: name.trim(),
      poskoName: poskoName.trim(),
      phone: cleanPhone,
      location: location,
      updatedAt: DateTime.now(),
    );

    if (cleanPhone != current.phone) {
      _accounts.remove(current.phone);
      unawaited(_deleteAccount(current.phone));
      // Data lokal tetap milik akun ini meski nomornya berganti.
      unawaited(LocalDataOwner.renameOwner(current.phone, cleanPhone));
    }
    _accounts[cleanPhone] = updated;
    _current = updated;
    unawaited(_saveSession(updated.phone));
    unawaited(_upsertAccount(updated));
    unawaited(ApiService.instance.updateProfile(updated));
    notifyListeners();
    return true;
  }

  Future<void> _upsertAccount(PoskoAccount account) async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.insert(
      'accounts',
      account.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> _deleteAccount(String phone) async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.delete('accounts', where: 'phone = ?', whereArgs: [phone]);
  }
}
