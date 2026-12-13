import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/item.dart';
import '../models/penyaluran.dart';
import '../models/stok_barang.dart';
import 'penerimaan_repository.dart';
import 'posko_database.dart';
import 'sync_meta_repository.dart';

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

    // Data contoh (seed) hanya untuk test & tampilan awal versi lama.
    // Di HP sungguhan dihapus agar tidak ada data palsu berstatus Terkirim.
    await db.delete(
      'penyaluran_bantuan',
      where: 'client_id LIKE ?',
      whereArgs: ['%-seed-%'],
    );
    final rows =
        await db.query('penyaluran_bantuan', orderBy: 'tanggal DESC');
    _riwayat.clear(); // database kosong = belum ada data, tanpa data contoh
    if (rows.isNotEmpty) {
      _riwayat.addAll(rows.map(Penyaluran.fromMap));
    }
    notifyListeners();
  }

  /// Menghapus seluruh data penyaluran di HP (dipakai saat akun lain masuk
  /// di HP ini, agar data antar-akun tidak tercampur — NFR-11).
  Future<void> clearLocal() async {
    _riwayat.clear();
    notifyListeners();
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.delete('penyaluran_bantuan');
  }

  List<Penyaluran> get riwayat => List.unmodifiable(_riwayat);

  List<Penyaluran> get pendingItems => _riwayat
      .where((p) => p.syncStatus != SyncStatus.sent)
      .toList(growable: false);

  /// Kunci unik stok: pasangan `(jenisBarang, satuan)` (case-insensitive)
  /// agar barang yang sama dengan satuan berbeda (mis. Air Mineral botol vs dus)
  /// tidak digabung menjadi satu.
  static String stockKey(String jenisBarang, String satuan) {
    final nama = jenisBarang.trim().toLowerCase();
    final unit = satuan.trim().isEmpty ? 'unit' : satuan.trim().toLowerCase();
    return '$nama|$unit';
  }

  /// Daftar rekap stok posko: `Total Diterima (Modul D) - Total Tersalur (Modul E)`,
  /// dikelompokkan per pasangan `(jenisBarang, satuan)`.
  List<StokBarang> get stok {
    final receivedItems = PenerimaanRepository.instance.items;

    final Map<String, ({String nama, String satuan, int total})> aggregated = {};
    for (final entry in receivedItems) {
      final satuan =
          entry.satuan.trim().isEmpty ? 'unit' : entry.satuan.trim();
      final key = stockKey(entry.jenisBarang, satuan);
      final existing = aggregated[key];
      if (existing == null) {
        aggregated[key] = (
          nama: entry.jenisBarang.trim(),
          satuan: satuan,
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
      final key = stockKey(p.jenisBarang, p.satuan);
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
      fotoUrl: baru.fotoUrl,
    );
    _riwayat[idx] = preserved;
    unawaited(_upsert(preserved));
    notifyListeners();
  }

  void remove(Penyaluran p) {
    final index = _riwayat.indexWhere((e) => e.id == p.id);
    if (index != -1) {
      SyncMetaRepository.instance.addTombstone(
        SyncMetaRepository.entityPenyaluran,
        _riwayat[index].clientId,
      );
      _riwayat.removeAt(index);
    }
    unawaited(_delete(p.id));
    notifyListeners();
  }

  /// Penyaluran dengan foto lokal yang belum diunggah ke server.
  List<Penyaluran> get itemsNeedingPhotoUpload =>
      _riwayat.where((p) => p.perluUnggahFoto).toList(growable: false);

  /// Menyimpan URL foto server tanpa mengubah `updatedAt`; yang sudah `sent`
  /// kembali `pending` agar `foto_url` ikut terkirim.
  void attachPhotoUrl(String clientId, String url) {
    final index = _riwayat.indexWhere((e) => e.clientId == clientId);
    if (index == -1) return;
    final current = _riwayat[index];
    final updated = current.copyWith(
      fotoUrl: url,
      updatedAt: current.updatedAt,
      syncStatus:
          current.syncStatus == SyncStatus.sent ? SyncStatus.pending : null,
    );
    _riwayat[index] = updated;
    unawaited(_upsert(updated));
    notifyListeners();
  }

  /// Menandai data yang baru saja terkirim sebagai `sent` (lewati yang diubah saat pengiriman).
  int markSynced(Iterable<Penyaluran> pushed) {
    var synced = 0;
    for (final sent in pushed) {
      final i = _riwayat.indexWhere((e) => e.clientId == sent.clientId);
      if (i == -1) continue;
      final current = _riwayat[i];
      if (current.updatedAt != sent.updatedAt) continue;
      _riwayat[i] = current.copyWith(
        syncStatus: SyncStatus.sent,
        updatedAt: current.updatedAt,
      );
      unawaited(_upsert(_riwayat[i]));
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
          .hasTombstone(SyncMetaRepository.entityPenyaluran, clientId)) {
        continue;
      }
      final remoteUpdated = (row['updated_at'] as num?)?.toInt() ?? 0;
      final deleted = row['deleted_at'] != null;
      final index = _riwayat.indexWhere((e) => e.clientId == clientId);
      final local = index == -1 ? null : _riwayat[index];
      final localUpdated = local?.updatedAt.millisecondsSinceEpoch ?? 0;

      if (deleted) {
        if (local != null && remoteUpdated >= localUpdated) {
          _riwayat.removeAt(index);
          unawaited(_delete(local.id));
          changed++;
        }
        continue;
      }

      if (local != null && remoteUpdated <= localUpdated) continue;
      try {
        final merged = Penyaluran.fromServerMap(row, local: local);
        if (local == null) {
          _riwayat.add(merged);
        } else {
          _riwayat[index] = merged;
        }
        unawaited(_upsert(merged));
        changed++;
      } catch (_) {
        // Baris server tidak valid: lewati.
      }
    }
    if (changed > 0) {
      _riwayat.sort((a, b) => b.tanggal.compareTo(a.tanggal));
      notifyListeners();
    }
    return changed;
  }

  int markAllSynced() {
    var synced = 0;
    for (var i = 0; i < _riwayat.length; i++) {
      if (_riwayat[i].syncStatus != SyncStatus.sent) {
        _riwayat[i] = _riwayat[i].copyWith(
          syncStatus: SyncStatus.sent,
          updatedAt: _riwayat[i].updatedAt,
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
