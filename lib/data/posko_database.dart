import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart'
    show databaseFactoryFfiWebNoWebWorker;

/// Database SQLite terpadu PoskoSync (single source of truth offline-first).
///
/// Menyimpan 5 tabel sesuai PRD v2.0:
/// - `accounts`: akun & profil posko (password disimpan sebagai hash SHA-256)
/// - `kebutuhan`: kebutuhan bantuan posko (Modul A, B, C, D)
/// - `penerimaan_bantuan`: bantuan yang diterima posko (Modul D → menambah stok Modul E)
/// - `penyaluran_bantuan`: distribusi bantuan ke pengungsi (Modul E → mengurangi stok)
/// - `sync_logs`: riwayat aktivitas sinkronisasi otomatis & manual (Modul C)
///
/// Jika berjalan pada lingkungan unit/widget test tanpa native plugin sqflite,
/// [database] mengembalikan `null` sehingga repositori tetap bekerja aman di memori.
class PoskoDatabase {
  PoskoDatabase._();
  static final PoskoDatabase instance = PoskoDatabase._();

  static const _dbName = 'poskosync.db';
  static const _dbVersion = 1;

  Database? _db;
  bool _unavailable = false;

  Future<Database?> get database async {
    if (_unavailable) return null;
    if (_db != null && _db!.isOpen) return _db;
    try {
      _db = await _open();
      return _db;
    } catch (_) {
      _unavailable = true;
      return null;
    }
  }

  Future<Database> _open() async {
    if (kIsWeb) {
      return databaseFactoryFfiWebNoWebWorker.openDatabase(
        _dbName,
        options: OpenDatabaseOptions(
          version: _dbVersion,
          onCreate: _onCreate,
        ),
      );
    }
    final dir = await getDatabasesPath();
    return openDatabase(
      join(dir, _dbName),
      version: _dbVersion,
      onCreate: _onCreate,
    );
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE accounts (
        phone TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        posko_name TEXT NOT NULL,
        password_hash TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE kebutuhan (
        id TEXT PRIMARY KEY,
        client_id TEXT NOT NULL UNIQUE,
        title TEXT NOT NULL,
        quantity INTEGER NOT NULL,
        unit TEXT NOT NULL,
        urgency TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        has_photo INTEGER NOT NULL DEFAULT 0,
        photo_path TEXT,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        posko_name TEXT NOT NULL DEFAULT 'Posko Demo'
      )
    ''');

    await db.execute('''
      CREATE TABLE penerimaan_bantuan (
        id TEXT PRIMARY KEY,
        client_id TEXT NOT NULL UNIQUE,
        kebutuhan_client_id TEXT,
        jenis_barang TEXT NOT NULL,
        jumlah_diterima INTEGER NOT NULL,
        satuan TEXT NOT NULL,
        catatan TEXT NOT NULL DEFAULT '',
        received_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'pending'
      )
    ''');

    await db.execute('''
      CREATE TABLE penyaluran_bantuan (
        id TEXT PRIMARY KEY,
        client_id TEXT NOT NULL UNIQUE,
        nama_penerima TEXT NOT NULL,
        jenis_barang TEXT NOT NULL,
        jumlah INTEGER NOT NULL,
        satuan TEXT NOT NULL,
        foto_path TEXT,
        tanggal INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'pending'
      )
    ''');

    await db.execute('''
      CREATE TABLE sync_logs (
        id TEXT PRIMARY KEY,
        synced_at INTEGER NOT NULL,
        total_attempted INTEGER NOT NULL,
        success_count INTEGER NOT NULL,
        failed_count INTEGER NOT NULL,
        is_success INTEGER NOT NULL,
        message TEXT NOT NULL
      )
    ''');
  }
}
