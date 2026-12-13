import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'posko_database.dart';

/// Penghapusan lokal yang belum dikirim ke server (tombstone / soft delete).
class SyncTombstone {
  final String entity;
  final String clientId;
  final DateTime deletedAt;

  const SyncTombstone({
    required this.entity,
    required this.clientId,
    required this.deletedAt,
  });

  Map<String, Object?> toPayload() => {
        'client_id': clientId,
        'deleted_at': deletedAt.millisecondsSinceEpoch,
        'updated_at': deletedAt.millisecondsSinceEpoch,
      };
}

/// Metadata pull sync: kursor `last_pull_at` per akun dan antrean tombstone.
///
/// Tombstone dicatat saat pengguna menghapus data di HP, lalu dikirim pada
/// `POST /api/sync` (`deleted: {...}`) sehingga server menandai `deleted_at`.
class SyncMetaRepository extends ChangeNotifier {
  SyncMetaRepository._();
  static final SyncMetaRepository instance = SyncMetaRepository._();

  static const entityKebutuhan = 'kebutuhan';
  static const entityPenerimaan = 'penerimaan';
  static const entityPenyaluran = 'penyaluran';

  final List<SyncTombstone> _tombstones = [];
  final Map<String, int> _lastPull = {};
  final Map<String, String> _values = {};
  bool _loaded = false;

  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;

    final tombs = await db.query('sync_tombstones');
    _tombstones
      ..clear()
      ..addAll(tombs.map((row) => SyncTombstone(
            entity: row['entity'] as String,
            clientId: row['client_id'] as String,
            deletedAt: DateTime.fromMillisecondsSinceEpoch(
                (row['deleted_at'] as num).toInt()),
          )));

    final metas = await db.query('sync_meta');
    for (final row in metas) {
      final key = row['key'] as String;
      if (key.startsWith('last_pull_at:')) {
        _lastPull[key] = int.tryParse(row['value'] as String) ?? 0;
      } else {
        _values[key] = (row['value'] as String?) ?? '';
      }
    }
    notifyListeners();
  }

  List<SyncTombstone> get tombstones => List.unmodifiable(_tombstones);

  List<SyncTombstone> tombstonesFor(String entity) =>
      _tombstones.where((t) => t.entity == entity).toList(growable: false);

  bool hasTombstone(String entity, String clientId) => _tombstones
      .any((t) => t.entity == entity && t.clientId == clientId);

  void addTombstone(String entity, String clientId) {
    _tombstones.removeWhere(
        (t) => t.entity == entity && t.clientId == clientId);
    final tomb = SyncTombstone(
      entity: entity,
      clientId: clientId,
      deletedAt: DateTime.now(),
    );
    _tombstones.add(tomb);
    unawaited(_saveTombstone(tomb));
    notifyListeners();
  }

  /// Menghapus tombstone yang sudah diterima server (hanya yang ikut terkirim).
  void clearTombstones(Iterable<SyncTombstone> sent) {
    for (final tomb in sent) {
      _tombstones.removeWhere((t) =>
          t.entity == tomb.entity &&
          t.clientId == tomb.clientId &&
          t.deletedAt == tomb.deletedAt);
      unawaited(_deleteTombstone(tomb));
    }
    notifyListeners();
  }

  /// Menghapus tombstone yang belum terkirim & mereset kursor pull akun
  /// [phone] agar seluruh datanya ditarik ulang dari server.
  Future<void> resetForAccount(String phone) async {
    _tombstones.clear();
    _lastPull.remove(_key(phone));
    notifyListeners();
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.delete('sync_tombstones');
    await db.delete('sync_meta', where: 'key = ?', whereArgs: [_key(phone)]);
  }

  static String _key(String phone) => 'last_pull_at:$phone';

  /// Nilai pengaturan sederhana (mis. alamat server) yang tersimpan di SQLite.
  String? value(String key) => _values[key];

  Future<void> setValue(String key, String value) async {
    _values[key] = value;
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.insert(
      'sync_meta',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Kursor pull terakhir (waktu server, ms) untuk akun [phone]; 0 = belum pernah.
  int lastPullAt(String phone) => _lastPull[_key(phone)] ?? 0;

  Future<void> setLastPullAt(String phone, int serverTimeMs) async {
    _lastPull[_key(phone)] = serverTimeMs;
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.insert(
      'sync_meta',
      {'key': _key(phone), 'value': '$serverTimeMs'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> _saveTombstone(SyncTombstone tomb) async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.insert(
      'sync_tombstones',
      {
        'entity': tomb.entity,
        'client_id': tomb.clientId,
        'deleted_at': tomb.deletedAt.millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> _deleteTombstone(SyncTombstone tomb) async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.delete(
      'sync_tombstones',
      where: 'entity = ? AND client_id = ? AND deleted_at = ?',
      whereArgs: [
        tomb.entity,
        tomb.clientId,
        tomb.deletedAt.millisecondsSinceEpoch,
      ],
    );
  }
}
