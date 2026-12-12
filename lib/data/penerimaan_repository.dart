import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/item.dart';
import '../models/penerimaan.dart';
import 'posko_database.dart';
import 'sync_meta_repository.dart';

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

    // Data contoh (seed) hanya untuk test & tampilan awal versi lama.
    // Di HP sungguhan dihapus agar tidak ada data palsu berstatus Terkirim.
    await db.delete(
      'penerimaan_bantuan',
      where: 'client_id LIKE ?',
      whereArgs: ['%-seed-%'],
    );
    final rows =
        await db.query('penerimaan_bantuan', orderBy: 'received_at DESC');
    _items.clear(); // database kosong = belum ada data, tanpa data contoh
    if (rows.isNotEmpty) {
      _items.addAll(rows.map(PenerimaanBantuan.fromMap));
    }
    notifyListeners();
  }

  /// Menghapus seluruh data penerimaan di HP (dipakai saat akun lain masuk
  /// di HP ini, agar data antar-akun tidak tercampur — NFR-11).
  Future<void> clearLocal() async {
    _items.clear();
    notifyListeners();
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.delete('penerimaan_bantuan');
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
    final index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      SyncMetaRepository.instance.addTombstone(
        SyncMetaRepository.entityPenerimaan,
        _items[index].clientId,
      );
      _items.removeAt(index);
    }
    unawaited(_delete(id));
    notifyListeners();
  }

  /// Menandai data yang baru saja terkirim sebagai `sent` (lewati yang diubah saat pengiriman).
  int markSynced(Iterable<PenerimaanBantuan> pushed) {
    var synced = 0;
    for (final sent in pushed) {
      final i = _items.indexWhere((e) => e.clientId == sent.clientId);
      if (i == -1) continue;
      final current = _items[i];
      if (current.updatedAt != sent.updatedAt) continue;
      _items[i] = current.copyWith(
        syncStatus: SyncStatus.sent,
        updatedAt: current.updatedAt,
      );
      unawaited(_upsert(_items[i]));
      synced++;
    }
    if (synced > 0) notifyListeners();
    return synced;
  }

  /// Menggabungkan perubahan dari `GET /api/sync` (last-write-wins berdasar `updated_at`).
  int mergeRemote(List<Map<String, dynamic>> rows) {
    var changed = 0;
    for (final row in rows) {
      final clientId = row['client_id']?.toString();
      if (clientId == null || clientId.contains('-seed-')) continue;
      if (SyncMetaRepository.instance
          .hasTombstone(SyncMetaRepository.entityPenerimaan, clientId)) {
        continue;
      }
      final remoteUpdated = (row['updated_at'] as num?)?.toInt() ?? 0;
      final deleted = row['deleted_at'] != null;
      final index = _items.indexWhere((e) => e.clientId == clientId);
      final local = index == -1 ? null : _items[index];
      final localUpdated = local?.updatedAt.millisecondsSinceEpoch ?? 0;

      if (deleted) {
        if (local != null && remoteUpdated >= localUpdated) {
          _items.removeAt(index);
          unawaited(_delete(local.id));
          changed++;
        }
        continue;
      }

      if (local != null && remoteUpdated <= localUpdated) continue;
      try {
        final merged = PenerimaanBantuan.fromServerMap(row, local: local);
        if (local == null) {
          _items.add(merged);
        } else {
          _items[index] = merged;
        }
        unawaited(_upsert(merged));
        changed++;
      } catch (_) {
        // Baris server tidak valid: lewati.
      }
    }
    if (changed > 0) {
      _items.sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
      notifyListeners();
    }
    return changed;
  }

  int markAllSynced() {
    var synced = 0;
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].syncStatus != SyncStatus.sent) {
        _items[i] = _items[i].copyWith(
          syncStatus: SyncStatus.sent,
          updatedAt: _items[i].updatedAt,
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
