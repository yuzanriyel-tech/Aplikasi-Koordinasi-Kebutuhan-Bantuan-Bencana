import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/posko_account.dart';
import '../models/posko_location.dart';
import '../services/api_service.dart';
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
    notifyListeners();
  }

  bool isRegistered(String phone) => _accounts.containsKey(phone.trim());

  bool login(String phone, String password) {
    final account = _accounts[phone.trim()];
    if (account == null || account.passwordHash != hashPassword(password)) {
      return false;
    }
    _current = account;
    unawaited(ApiService.instance.loginWithAccount(account));
    notifyListeners();
    return true;
  }

  void logout() {
    _current = null;
    ApiService.instance.clearSession();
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
    }
    _accounts[cleanPhone] = updated;
    _current = updated;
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
