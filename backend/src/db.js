const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { DatabaseSync } = require('node:sqlite');

function hashPassword(raw) {
  return crypto.createHash('sha256').update(String(raw)).digest('hex');
}

function openDatabase(dbPath) {
  const resolved =
    dbPath ||
    process.env.DB_PATH ||
    path.join(__dirname, '..', 'data', 'poskosync_server.db');

  if (resolved !== ':memory:') {
    fs.mkdirSync(path.dirname(resolved), { recursive: true });
  }

  const db = new DatabaseSync(resolved);
  db.exec('PRAGMA journal_mode = WAL;');
  db.exec('PRAGMA foreign_keys = ON;');

  db.exec(`
    CREATE TABLE IF NOT EXISTS accounts (
      phone TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      posko_name TEXT NOT NULL,
      password_hash TEXT NOT NULL,
      latitude REAL NOT NULL,
      longitude REAL NOT NULL,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS kebutuhan (
      client_id TEXT PRIMARY KEY,
      id TEXT NOT NULL,
      account_phone TEXT NOT NULL,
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
      sync_status TEXT NOT NULL DEFAULT 'sent',
      posko_name TEXT NOT NULL DEFAULT 'Posko Demo'
    );

    CREATE TABLE IF NOT EXISTS penerimaan_bantuan (
      client_id TEXT PRIMARY KEY,
      id TEXT NOT NULL,
      account_phone TEXT NOT NULL,
      kebutuhan_client_id TEXT,
      jenis_barang TEXT NOT NULL,
      jumlah_diterima INTEGER NOT NULL,
      satuan TEXT NOT NULL,
      catatan TEXT NOT NULL DEFAULT '',
      received_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      sync_status TEXT NOT NULL DEFAULT 'sent'
    );

    CREATE TABLE IF NOT EXISTS penyaluran_bantuan (
      client_id TEXT PRIMARY KEY,
      id TEXT NOT NULL,
      account_phone TEXT NOT NULL,
      nama_penerima TEXT NOT NULL,
      jenis_barang TEXT NOT NULL,
      jumlah INTEGER NOT NULL,
      satuan TEXT NOT NULL,
      foto_path TEXT,
      tanggal INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      sync_status TEXT NOT NULL DEFAULT 'sent'
    );

    CREATE TABLE IF NOT EXISTS sync_audit (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      account_phone TEXT NOT NULL,
      synced_at INTEGER NOT NULL,
      kebutuhan_count INTEGER NOT NULL DEFAULT 0,
      penerimaan_count INTEGER NOT NULL DEFAULT 0,
      penyaluran_count INTEGER NOT NULL DEFAULT 0
    );
  `);

  // Seed akun demo default sesuai PRD & aplikasi Flutter (081234567890 / password123)
  const demoExists = db
    .prepare('SELECT phone FROM accounts WHERE phone = ?')
    .get('081234567890');
  if (!demoExists) {
    const seedTime = Date.UTC(2026, 9, 9, 1, 0, 0);
    db.prepare(
      `INSERT INTO accounts
        (phone, name, posko_name, password_hash, latitude, longitude, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`
    ).run(
      '081234567890',
      'Koordinator Demo',
      'Posko Demo',
      hashPassword('password123'),
      -0.9471,
      100.4172,
      seedTime,
      seedTime
    );
  }

  return db;
}

module.exports = { openDatabase, hashPassword };
