import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../widgets/posko_dialog.dart';
import 'distribution_repository.dart';
import 'item_repository.dart';
import 'penerimaan_repository.dart';
import 'posko_database.dart';
import 'sync_log_repository.dart';
import 'sync_meta_repository.dart';

/// Satu HP hanya menyimpan data milik SATU akun posko dalam satu waktu
/// (NFR-11: data posko tidak tampil ke akun lain).
///
/// Saat akun lain masuk di HP yang sama, data lokal akun sebelumnya
/// dibersihkan lalu data akun baru ditarik dari server. Jika masih ada data
/// yang belum terkirim, pengguna diperingatkan lebih dulu.
class LocalDataOwner {
  LocalDataOwner._();

  static const _key = 'data_owner_phone';

  static Future<String?> _read() async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return null;
    final rows = await db.query(
      'sync_meta',
      where: 'key = ?',
      whereArgs: [_key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  static Future<void> _write(String phone) async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.insert(
      'sync_meta',
      {'key': _key, 'value': phone},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static int get _pendingTotal =>
      ItemRepository.instance.pendingCount +
      PenerimaanRepository.instance.pendingItems.length +
      DistributionRepository.instance.pendingItems.length;

  /// Nomor telepon pemilik data diganti lewat Profil: data tetap miliknya.
  static Future<void> renameOwner(String oldPhone, String newPhone) async {
    if (await _read() == oldPhone) await _write(newPhone);
  }

  /// Dipanggil setelah login berhasil. Mengembalikan `false` jika pengguna
  /// membatalkan (data akun lain yang belum terkirim tidak jadi dihapus).
  static Future<bool> prepareFor(BuildContext context, String phone) async {
    final owner = await _read();
    if (owner == null || owner == phone) {
      await _write(phone);
      return true;
    }

    final pending = _pendingTotal;
    if (pending > 0) {
      if (!context.mounted) return false;
      final lanjut = await showPoskoDialog(
        context,
        title: 'Data akun lain belum terkirim',
        message:
            'Di HP ini masih ada $pending data milik akun $owner yang belum '
            'terkirim ke server. Jika lanjut masuk dengan akun $phone, data '
            'tersebut dihapus dari HP ini.\n\nSaran: batalkan, masuk dengan '
            'akun $owner, lalu tunggu sampai data terkirim saat online.',
        confirmLabel: 'Hapus & lanjut',
        cancelLabel: 'Batal',
        isError: true,
      );
      if (lanjut != true) return false;
    }

    await Future.wait([
      ItemRepository.instance.clearLocal(),
      PenerimaanRepository.instance.clearLocal(),
      DistributionRepository.instance.clearLocal(),
      SyncLogRepository.instance.clearLocal(),
      SyncMetaRepository.instance.resetForAccount(phone),
    ]);
    await _write(phone);
    return true;
  }
}
