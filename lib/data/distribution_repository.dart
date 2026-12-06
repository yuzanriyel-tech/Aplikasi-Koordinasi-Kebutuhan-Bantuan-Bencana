import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/item.dart';
import '../models/penyaluran.dart';
import '../models/stok_barang.dart';
import 'penerimaan_repository.dart';
import 'posko_database.dart';

/// Repositori distribusi & rekap stok posko (Modul E — FR-27 s.d. FR-31).
///
/// Sesuai PRD v2.0, sisa stok posko dihitung otomatis dan deterministik dari:
///   `Total Bantuan Diterima (PenerimaanRepository / Modul D)`
///   dikurangi `Total Penyaluran ke Pengungsi (DistributionRepository / Modul E)`.
class DistributionRepository extends ChangeNotifier {
  DistributionRepository._() {
    PenerimaanRepository.instance.addListener(notifyListeners);
  }

  static final DistributionRepository instance = DistributionRepository._();

  static List<Penyaluran> _seedPenyaluran() => [
        Penyaluran(
          id: 'dist-1',
          clientId: 'dist-seed-1',
          namaPenerima: 'zira',
          jenisBarang: 'Air Mineral',
          jumlah: 2,
          satuan: 'dus',
          tanggal: DateTime(2026, 11, 27, 10, 25),
          syncStatus: SyncStatus.sent,
        ),
      ];

  final List<Penyaluran> _riwayat = _seedPenyaluran();
  bool _loaded = false;

  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;

    final rows =
        await db.query('penyaluran_bantuan', orderBy: 'tanggal DESC');
    if (rows.isEmpty) {
      final batch = db.batch();
      for (final p in _riwayat) {
        batch.insert(
          'penyaluran_bantuan',
          p.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    } else {
      _riwayat
        ..clear()
        ..addAll(rows.map(Penyaluran.fromMap));
    }
    notifyListeners();
  }

  List<Penyaluran> get riwayat => List.unmodifiable(_riwayat);

  List<Penyaluran> get pendingItems => _riwayat
      .where((p) => p.syncStatus != SyncStatus.sent)
      .toList(growable: false);

  /// Daftar rekap stok posko: `Total Diterima (Modul D) - Total Tersalur (Modul E)`.
  List<StokBarang> get stok {
    final receivedItems = PenerimaanRepository.instance.items;

    final Map<String, ({String nama, String satuan, int total})> aggregated = {};
    for (final entry in receivedItems) {
      final key = entry.jenisBarang.trim().toLowerCase();
      final existing = aggregated[key];
      if (existing == null) {
        aggregated[key] = (
          nama: entry.jenisBarang.trim(),
          satuan: entry.satuan.trim().isEmpty ? 'unit' : entry.satuan.trim(),
          total: entry.jumlahDiterima,
        );
      } else {
        aggregated[key] = (
          nama: existing.nama,
          satuan: existing.satuan,
          total: existing.total + entry.jumlahDiterima,
        );
      }
    }

    final Map<String, int> tersalurByKey = {};
    for (final p in _riwayat) {
      final key = p.jenisBarang.trim().toLowerCase();
      tersalurByKey[key] = (tersalurByKey[key] ?? 0) + p.jumlah;
    }

    return aggregated.entries.map((entry) {
      final data = entry.value;
      final tersalur = tersalurByKey[entry.key] ?? 0;
      return StokBarang(
        nama: data.nama,
        satuan: data.satuan,
        awal: data.total,
        tersalur: tersalur,
      );
    }).toList(growable: false);
  }

  void add(Penyaluran p) {
    _riwayat.insert(0, p);
    unawaited(_upsert(p));
    notifyListeners();
  }

  void update(Penyaluran lama, Penyaluran baru) {
    final i = _riwayat.indexWhere((e) => e.id == lama.id);
    final idx = i != -1 ? i : _riwayat.indexOf(lama);
    if (idx == -1) return;
    final preserved = Penyaluran(
      id: lama.id,
      clientId: lama.clientId,
      namaPenerima: baru.namaPenerima,
      jenisBarang: baru.jenisBarang,
      jumlah: baru.jumlah,
      satuan: baru.satuan,
      tanggal: baru.tanggal,
      updatedAt: DateTime.now(),
      syncStatus: SyncStatus.pending,
      fotoPath: baru.fotoPath,
    );
    _riwayat[idx] = preserved;
    unawaited(_upsert(preserved));
    notifyListeners();
  }

  void remove(Penyaluran p) {
    _riwayat.removeWhere((e) => e.id == p.id);
    unawaited(_delete(p.id));
    notifyListeners();
  }

  int markAllSynced() {
    var synced = 0;
    final now = DateTime.now();
    for (var i = 0; i < _riwayat.length; i++) {
      if (_riwayat[i].syncStatus != SyncStatus.sent) {
        _riwayat[i] = _riwayat[i].copyWith(
          syncStatus: SyncStatus.sent,
          updatedAt: now,
        );
        unawaited(_upsert(_riwayat[i]));
        synced++;
      }
    }
    if (synced > 0) notifyListeners();
    return synced;
  }

  Future<void> _upsert(Penyaluran p) async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.insert(
      'penyaluran_bantuan',
      p.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> _delete(String id) async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.delete('penyaluran_bantuan', where: 'id = ?', whereArgs: [id]);
  }
}
