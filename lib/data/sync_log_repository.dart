import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/sync_log.dart';
import 'posko_database.dart';

/// Repositori log riwayat sinkronisasi (Modul C — FR-18).
class SyncLogRepository extends ChangeNotifier {
  SyncLogRepository._();
  static final SyncLogRepository instance = SyncLogRepository._();

  static List<SyncLog> _seedLogs() => [
        SyncLog(
          id: 'log-seed-1',
          syncedAt: DateTime(2026, 10, 9, 10, 50),
          totalAttempted: 3,
          successCount: 3,
          failedCount: 0,
          isSuccess: true,
          message:
              'Sinkronisasi awal selesai (Beras, Air Mineral, Mie Instan).',
        ),
      ];

  final List<SyncLog> _logs = _seedLogs();
  bool _loaded = false;

  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;

    final rows = await db.query('sync_logs', orderBy: 'synced_at DESC');
    if (rows.isEmpty) {
      final batch = db.batch();
      for (final log in _logs) {
        batch.insert(
          'sync_logs',
          log.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    } else {
      _logs
        ..clear()
        ..addAll(rows.map(SyncLog.fromMap));
    }
    notifyListeners();
  }

  List<SyncLog> get logs => List.unmodifiable(_logs);

  void add(SyncLog log) {
    _logs.insert(0, log);
    unawaited(_insert(log));
    notifyListeners();
  }

  Future<void> _insert(SyncLog log) async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.insert(
      'sync_logs',
      log.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
