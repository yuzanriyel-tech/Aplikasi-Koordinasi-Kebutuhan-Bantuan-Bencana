import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/item.dart';
import '../models/penerimaan.dart';
import 'posko_database.dart';

/// Repositori catatan penerimaan bantuan masuk posko (Modul D — FR-25).
/// Data dari repositori ini menjadi sumber utama penambahan stok posko di Modul E.
class PenerimaanRepository extends ChangeNotifier {
  PenerimaanRepository._();
  static final PenerimaanRepository instance = PenerimaanRepository._();

  static List<PenerimaanBantuan> _seedPenerimaan() => [
        PenerimaanBantuan(
          id: 'recv-1',
          clientId: 'recv-seed-1',
          kebutuhanClientId: 'need-seed-1',
          jenisBarang: 'Beras',
          jumlahDiterima: 100,
          satuan: 'kg',
          catatan: 'Pengiriman tahap awal dari BPBD.',
          receivedAt: DateTime(2026, 10, 9, 13, 0),
          syncStatus: SyncStatus.sent,
        ),
        PenerimaanBantuan(
          id: 'recv-2',
          clientId: 'recv-seed-2',
          kebutuhanClientId: 'need-seed-2',
          jenisBarang: 'Air Mineral',
          jumlahDiterima: 50,
          satuan: 'dus',
          catatan: 'Bantuan logistik air minum posko utama.',
          receivedAt: DateTime(2026, 10, 9, 13, 30),
          syncStatus: SyncStatus.sent,
        ),
        PenerimaanBantuan(
          id: 'recv-3',
          clientId: 'recv-seed-3',
          kebutuhanClientId: 'need-seed-3',
          jenisBarang: 'Mie Instan',
          jumlahDiterima: 50,
          satuan: 'dus',
          catatan: 'Stok dapur umum tahap pertama.',
          receivedAt: DateTime(2026, 10, 9, 14, 0),
          syncStatus: SyncStatus.sent,
        ),
      ];

  final List<PenerimaanBantuan> _items = _seedPenerimaan();
  bool _loaded = false;

  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;

    final rows =
        await db.query('penerimaan_bantuan', orderBy: 'received_at DESC');
    if (rows.isEmpty) {
      final batch = db.batch();
      for (final item in _items) {
        batch.insert(
          'penerimaan_bantuan',
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    } else {
      _items
        ..clear()
        ..addAll(rows.map(PenerimaanBantuan.fromMap));
    }
    notifyListeners();
  }

  List<PenerimaanBantuan> get items => List.unmodifiable(_items);

  List<PenerimaanBantuan> get pendingItems => _items
      .where((e) => e.syncStatus != SyncStatus.sent)
      .toList(growable: false);

  /// Total jumlah yang sudah diterima untuk satu laporan kebutuhan tertentu.
  int totalReceivedForKebutuhan(String kebutuhanClientId) {
    var total = 0;
    for (final p in _items) {
      if (p.kebutuhanClientId == kebutuhanClientId) {
        total += p.jumlahDiterima;
      }
    }
    return total;
  }

  void add(PenerimaanBantuan entry) {
    _items.insert(0, entry);
    unawaited(_upsert(entry));
    notifyListeners();
  }

  void remove(String id) {
    _items.removeWhere((e) => e.id == id);
    unawaited(_delete(id));
    notifyListeners();
  }

  int markAllSynced() {
    var synced = 0;
    final now = DateTime.now();
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].syncStatus != SyncStatus.sent) {
        _items[i] = _items[i].copyWith(
          syncStatus: SyncStatus.sent,
          updatedAt: now,
        );
        unawaited(_upsert(_items[i]));
        synced++;
      }
    }
    if (synced > 0) notifyListeners();
    return synced;
  }

  Future<void> _upsert(PenerimaanBantuan entry) async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.insert(
      'penerimaan_bantuan',
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> _delete(String id) async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.delete('penerimaan_bantuan', where: 'id = ?', whereArgs: [id]);
  }
}
