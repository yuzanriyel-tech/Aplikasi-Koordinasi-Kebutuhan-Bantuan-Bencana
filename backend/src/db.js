const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { DatabaseSync } = require('node:sqlite');
const bcrypt = require('bcryptjs');

const BCRYPT_ROUNDS = Number(process.env.BCRYPT_ROUNDS || 10);

function legacySha256(raw) {
  return crypto.createHash('sha256').update(String(raw)).digest('hex');
}

function normalizePasswordInput({ password, password_hash } = {}) {
  if (
    password_hash !== undefined &&
    password_hash !== null &&
    String(password_hash).trim() !== ''
  ) {
    return String(password_hash).trim();
  }
  if (password !== undefined && password !== null && String(password) !== '') {
    return legacySha256(password);
  }
  return '';
}

function hashNormalizedPassword(normalized) {
  return bcrypt.hashSync(String(normalized), BCRYPT_ROUNDS);
}

function hashPassword(raw) {
  return hashNormalizedPassword(legacySha256(raw));
}

function isBcryptHash(value) {
  return typeof value === 'string' && /^\$2[aby]\$\d{2}\$/.test(value);
}

function verifyPassword(storedHash, credentials = {}) {
  const candidate = normalizePasswordInput(credentials);
  if (!candidate || !storedHash) {
    return { valid: false, needsUpgrade: false, upgradedHash: null };
  }

  if (isBcryptHash(storedHash)) {
    return {
      valid: bcrypt.compareSync(candidate, storedHash),
      needsUpgrade: false,
      upgradedHash: null,
    };
  }

  // Kompatibilitas akun lama berformat SHA-256 agar otomatis ter-upgrade ke bcrypt saat login
  const storedBuf = Buffer.from(String(storedHash), 'utf8');
  const candBuf = Buffer.from(candidate, 'utf8');
  const valid =
    storedBuf.length === candBuf.length &&
    crypto.timingSafeEqual(storedBuf, candBuf);

  return {
    valid,
    needsUpgrade: valid,
    upgradedHash: valid ? hashNormalizedPassword(candidate) : null,
  };
}

function ensureColumn(db, tableName, columnName, columnDef) {
  const cols = db.prepare(`PRAGMA table_info(${tableName})`).all();
  if (!cols.some((col) => col.name === columnName)) {
    db.exec(`ALTER TABLE ${tableName} ADD COLUMN ${columnName} ${columnDef};`);
  }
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
      photo_url TEXT,
      latitude REAL NOT NULL,
      longitude REAL NOT NULL,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      deleted_at INTEGER,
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
      deleted_at INTEGER,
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
      foto_url TEXT,
      tanggal INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      deleted_at INTEGER,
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

    CREATE TABLE IF NOT EXISTS uploads (
      filename TEXT PRIMARY KEY,
      account_phone TEXT NOT NULL,
      mime_type TEXT NOT NULL,
      size INTEGER NOT NULL,
      created_at INTEGER NOT NULL
    );
  `);

  // Perangkat penerima push notification FCM (Firebase Installation ID per akun posko)
  db.exec(`
    CREATE TABLE IF NOT EXISTS device_tokens (
      fid TEXT PRIMARY KEY,
      account_phone TEXT NOT NULL,
      platform TEXT NOT NULL DEFAULT 'android',
      updated_at INTEGER NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_device_tokens_account
      ON device_tokens(account_phone);
  `);

  // Migrasi aman untuk database lama yang sudah ada sebelumnya
  ensureColumn(db, 'kebutuhan', 'photo_url', 'TEXT');
  ensureColumn(db, 'kebutuhan', 'deleted_at', 'INTEGER');
  ensureColumn(db, 'penerimaan_bantuan', 'deleted_at', 'INTEGER');
  ensureColumn(db, 'penyaluran_bantuan', 'foto_url', 'TEXT');
  ensureColumn(db, 'penyaluran_bantuan', 'deleted_at', 'INTEGER');

  db.exec(`
    CREATE INDEX IF NOT EXISTS idx_kebutuhan_account_updated
      ON kebutuhan(account_phone, updated_at);
    CREATE INDEX IF NOT EXISTS idx_penerimaan_account_updated
      ON penerimaan_bantuan(account_phone, updated_at);
    CREATE INDEX IF NOT EXISTS idx_penyaluran_account_updated
      ON penyaluran_bantuan(account_phone, updated_at);
  `);

  // Hapus data contoh lama dari aplikasi versi sebelumnya (client_id "*-seed-*"),
  // agar server hanya berisi data posko sungguhan.
  db.exec(`
    DELETE FROM kebutuhan WHERE client_id LIKE '%-seed-%';
    DELETE FROM penerimaan_bantuan WHERE client_id LIKE '%-seed-%';
    DELETE FROM penyaluran_bantuan WHERE client_id LIKE '%-seed-%';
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

module.exports = {
  openDatabase,
  hashPassword,
  hashNormalizedPassword,
  normalizePasswordInput,
  verifyPassword,
  isBcryptHash,
};
