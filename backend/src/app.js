const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const express = require('express');
const cors = require('cors');
const multer = require('multer');
const {
  openDatabase,
  hashNormalizedPassword,
  normalizePasswordInput,
  verifyPassword,
} = require('./db');
const { signToken, requireAuth } = require('./auth');
const { validateRegister, validateSync } = require('./validators');
const { createNotifier } = require('./fcm');

const MAX_PHOTO_BYTES = 1024 * 1024; // 1 MB sesuai PRD
const ALLOWED_IMAGE_MIME = {
  'image/jpeg': '.jpg',
  'image/jpg': '.jpg',
  'image/png': '.png',
  'image/webp': '.webp',
};
const EXT_TO_IMAGE_MIME = {
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
  '.webp': 'image/webp',
};

function resolveImageMeta(file) {
  if (!file) return null;
  if (ALLOWED_IMAGE_MIME[file.mimetype]) {
    return {
      mimeType: file.mimetype === 'image/jpg' ? 'image/jpeg' : file.mimetype,
      ext: ALLOWED_IMAGE_MIME[file.mimetype],
    };
  }
  if (file.mimetype === 'application/octet-stream' && file.originalname) {
    const ext = path.extname(file.originalname).toLowerCase();
    const mimeType = EXT_TO_IMAGE_MIME[ext];
    if (mimeType) {
      return {
        mimeType,
        ext: ext === '.jpeg' ? '.jpg' : ext,
      };
    }
  }
  return null;
}

function sanitizeAccount(row) {
  if (!row) return null;
  return {
    phone: row.phone,
    name: row.name,
    posko_name: row.posko_name,
    latitude: row.latitude,
    longitude: row.longitude,
    created_at: row.created_at,
    updated_at: row.updated_at,
  };
}

function parseOptionalTimestamp(value) {
  if (value === undefined || value === null || value === '') return null;
  const num = Number(value);
  return Number.isFinite(num) && num > 0 ? Math.trunc(num) : null;
}

function createApp(dbPath, options = {}) {
  const db = openDatabase(dbPath);
  const uploadDir =
    options.uploadDir ||
    process.env.UPLOAD_DIR ||
    path.join(__dirname, '..', 'uploads');
  fs.mkdirSync(uploadDir, { recursive: true });

  const app = express();

  // Push notification FCM (opsional): tanpa kredensial, server tetap normal.
  const notifier = createNotifier(
    db,
    options.pushSender !== undefined ? options.pushSender : undefined
  );

  app.use(cors());
  app.use(express.json({ limit: '5mb' }));

  const upload = multer({
    storage: multer.memoryStorage(),
    limits: { fileSize: MAX_PHOTO_BYTES },
    fileFilter: (_req, file, cb) => {
      if (!resolveImageMeta(file)) {
        const err = new Error('Format foto harus JPG, PNG, atau WEBP.');
        err.statusCode = 400;
        return cb(err);
      }
      return cb(null, true);
    },
  });

  const handlePhotoUploadFields = upload.fields([
    { name: 'file', maxCount: 1 },
    { name: 'photo', maxCount: 1 },
  ]);

  app.get('/api/health', (_req, res) => {
    res.json({
      ok: true,
      service: 'PoskoSync REST API',
      version: '1.0.0',
      timestamp: Date.now(),
    });
  });

  // --- MODUL DASAR: AUTENTIKASI & PROFIL ---

  app.post('/api/auth/register', validateRegister, (req, res) => {
    const {
      name,
      phone,
      password,
      password_hash,
      posko_name,
      latitude = -0.9471,
      longitude = 100.4172,
    } = req.body || {};

    const cleanPhone = String(phone || '').trim();
    const cleanName = String(name || '').trim();
    const cleanPosko = String(posko_name || '').trim();
    const normalizedSecret = normalizePasswordInput({ password, password_hash });

    if (!cleanPhone || !cleanName || !cleanPosko || !normalizedSecret) {
      return res.status(400).json({
        ok: false,
        message: 'Nama, nomor telepon, nama posko, dan password wajib diisi.',
      });
    }

    const existing = db
      .prepare('SELECT phone FROM accounts WHERE phone = ?')
      .get(cleanPhone);
    if (existing) {
      return res.status(409).json({
        ok: false,
        message: 'Nomor telepon sudah terdaftar.',
      });
    }

    const finalHash = hashNormalizedPassword(normalizedSecret);
    const now = Date.now();
    db.prepare(
      `INSERT INTO accounts
        (phone, name, posko_name, password_hash, latitude, longitude, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`
    ).run(
      cleanPhone,
      cleanName,
      cleanPosko,
      finalHash,
      Number(latitude) || -0.9471,
      Number(longitude) || 100.4172,
      now,
      now
    );

    const account = db
      .prepare('SELECT * FROM accounts WHERE phone = ?')
      .get(cleanPhone);
    const token = signToken({
      phone: account.phone,
      posko_name: account.posko_name,
    });

    return res.status(201).json({
      ok: true,
      token,
      account: sanitizeAccount(account),
    });
  });

  app.post('/api/auth/login', (req, res) => {
    const { phone, password, password_hash } = req.body || {};
    const cleanPhone = String(phone || '').trim();

    const account = db
      .prepare('SELECT * FROM accounts WHERE phone = ?')
      .get(cleanPhone);
    const check = verifyPassword(account?.password_hash, {
      password,
      password_hash,
    });

    if (!account || !check.valid) {
      return res.status(401).json({
        ok: false,
        message: 'Nomor telepon atau password salah.',
      });
    }

    if (check.needsUpgrade && check.upgradedHash) {
      db.prepare(
        'UPDATE accounts SET password_hash = ?, updated_at = ? WHERE phone = ?'
      ).run(check.upgradedHash, Date.now(), account.phone);
    }

    const token = signToken({
      phone: account.phone,
      posko_name: account.posko_name,
    });

    return res.json({
      ok: true,
      token,
      account: sanitizeAccount(account),
    });
  });

  app.get('/api/profile', requireAuth, (req, res) => {
    const account = db
      .prepare('SELECT * FROM accounts WHERE phone = ?')
      .get(req.user.phone);
    if (!account) {
      return res
        .status(404)
        .json({ ok: false, message: 'Akun posko tidak ditemukan.' });
    }
    return res.json({ ok: true, account: sanitizeAccount(account) });
  });

  app.put('/api/profile', requireAuth, (req, res) => {
    const current = db
      .prepare('SELECT * FROM accounts WHERE phone = ?')
      .get(req.user.phone);
    if (!current) {
      return res
        .status(404)
        .json({ ok: false, message: 'Akun posko tidak ditemukan.' });
    }

    const { name, posko_name, phone, latitude, longitude } = req.body || {};
    const newPhone = String(phone || current.phone).trim();
    const newName = String(name || current.name).trim();
    const newPosko = String(posko_name || current.posko_name).trim();
    const newLat =
      latitude !== undefined ? Number(latitude) : current.latitude;
    const newLng =
      longitude !== undefined ? Number(longitude) : current.longitude;
    const now = Date.now();

    if (newPhone !== current.phone) {
      const taken = db
        .prepare('SELECT phone FROM accounts WHERE phone = ?')
        .get(newPhone);
      if (taken) {
        return res.status(409).json({
          ok: false,
          message: 'Nomor telepon baru sudah digunakan akun lain.',
        });
      }
      db.exec('BEGIN');
      try {
        db.prepare(
          `INSERT INTO accounts
            (phone, name, posko_name, password_hash, latitude, longitude, created_at, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?)`
        ).run(
          newPhone,
          newName,
          newPosko,
          current.password_hash,
          newLat,
          newLng,
          current.created_at,
          now
        );
        db.prepare(
          'UPDATE kebutuhan SET account_phone = ? WHERE account_phone = ?'
        ).run(newPhone, current.phone);
        db.prepare(
          'UPDATE penerimaan_bantuan SET account_phone = ? WHERE account_phone = ?'
        ).run(newPhone, current.phone);
        db.prepare(
          'UPDATE penyaluran_bantuan SET account_phone = ? WHERE account_phone = ?'
        ).run(newPhone, current.phone);
        db.prepare(
          'UPDATE uploads SET account_phone = ? WHERE account_phone = ?'
        ).run(newPhone, current.phone);
        db.prepare(
          'UPDATE device_tokens SET account_phone = ? WHERE account_phone = ?'
        ).run(newPhone, current.phone);
        db.prepare('DELETE FROM accounts WHERE phone = ?').run(current.phone);
        db.exec('COMMIT');
      } catch (err) {
        db.exec('ROLLBACK');
        return res
          .status(500)
          .json({ ok: false, message: 'Gagal memperbarui profil.' });
      }
    } else {
      db.prepare(
        `UPDATE accounts
         SET name = ?, posko_name = ?, latitude = ?, longitude = ?, updated_at = ?
         WHERE phone = ?`
      ).run(newName, newPosko, newLat, newLng, now, current.phone);
    }

    const updated = db
      .prepare('SELECT * FROM accounts WHERE phone = ?')
      .get(newPhone);
    const token = signToken({
      phone: updated.phone,
      posko_name: updated.posko_name,
    });

    return res.json({
      ok: true,
      token,
      account: sanitizeAccount(updated),
    });
  });

  // --- PUSH NOTIFICATION FCM: DAFTAR / HAPUS PERANGKAT ---

  function readFid(req) {
    const fid = String(req.body?.fid || '').trim();
    return fid.length >= 10 && fid.length <= 512 ? fid : '';
  }

  // Dipanggil aplikasi setelah login / saat Installation ID berubah.
  app.post('/api/fcm/token', requireAuth, (req, res) => {
    const fid = readFid(req);
    if (!fid) {
      return res
        .status(400)
        .json({ ok: false, message: 'Installation ID (fid) tidak valid.' });
    }
    // Satu perangkat hanya terhubung ke satu akun (akun terakhir yang login).
    db.prepare(
      `INSERT INTO device_tokens (fid, account_phone, platform, updated_at)
       VALUES (?, ?, 'android', ?)
       ON CONFLICT(fid) DO UPDATE SET
         account_phone = excluded.account_phone,
         updated_at = excluded.updated_at`
    ).run(fid, req.user.phone, Date.now());
    return res.json({ ok: true, push_enabled: notifier.enabled });
  });

  // Dipanggil saat logout. Tidak wajib token karena sesi lokal sudah dihapus;
  // FID bersifat acak dan hanya diketahui perangkat itu sendiri.
  app.delete('/api/fcm/token', (req, res) => {
    const fid = readFid(req);
    if (!fid) {
      return res
        .status(400)
        .json({ ok: false, message: 'Installation ID (fid) tidak valid.' });
    }
    const result = db.prepare('DELETE FROM device_tokens WHERE fid = ?').run(fid);
    return res.json({ ok: true, deleted: result.changes });
  });

  // --- MODUL C: SINKRONISASI BATCH ANTI-DUPLIKAT (UNIQUE client_id) ---

  const upsertKebutuhan = db.prepare(`
    INSERT INTO kebutuhan (
      client_id, id, account_phone, title, quantity, unit, urgency,
      note, has_photo, photo_path, photo_url, latitude, longitude,
      created_at, updated_at, deleted_at, sync_status, posko_name
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'sent', ?)
    ON CONFLICT(client_id) DO UPDATE SET
      title = excluded.title,
      quantity = excluded.quantity,
      unit = excluded.unit,
      urgency = excluded.urgency,
      note = excluded.note,
      has_photo = excluded.has_photo,
      photo_path = excluded.photo_path,
      photo_url = COALESCE(excluded.photo_url, kebutuhan.photo_url),
      latitude = excluded.latitude,
      longitude = excluded.longitude,
      updated_at = excluded.updated_at,
      deleted_at = excluded.deleted_at,
      sync_status = 'sent',
      posko_name = excluded.posko_name
    WHERE excluded.updated_at >= kebutuhan.updated_at
      AND kebutuhan.account_phone = excluded.account_phone
  `);

  const upsertPenerimaan = db.prepare(`
    INSERT INTO penerimaan_bantuan (
      client_id, id, account_phone, kebutuhan_client_id,
      jenis_barang, jumlah_diterima, satuan, catatan,
      received_at, updated_at, deleted_at, sync_status
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'sent')
    ON CONFLICT(client_id) DO UPDATE SET
      kebutuhan_client_id = excluded.kebutuhan_client_id,
      jenis_barang = excluded.jenis_barang,
      jumlah_diterima = excluded.jumlah_diterima,
      satuan = excluded.satuan,
      catatan = excluded.catatan,
      updated_at = excluded.updated_at,
      deleted_at = excluded.deleted_at,
      sync_status = 'sent'
    WHERE excluded.updated_at >= penerimaan_bantuan.updated_at
      AND penerimaan_bantuan.account_phone = excluded.account_phone
  `);

  const upsertPenyaluran = db.prepare(`
    INSERT INTO penyaluran_bantuan (
      client_id, id, account_phone, nama_penerima,
      jenis_barang, jumlah, satuan, foto_path, foto_url,
      tanggal, updated_at, deleted_at, sync_status
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'sent')
    ON CONFLICT(client_id) DO UPDATE SET
      nama_penerima = excluded.nama_penerima,
      jenis_barang = excluded.jenis_barang,
      jumlah = excluded.jumlah,
      satuan = excluded.satuan,
      foto_path = excluded.foto_path,
      foto_url = COALESCE(excluded.foto_url, penyaluran_bantuan.foto_url),
      updated_at = excluded.updated_at,
      deleted_at = excluded.deleted_at,
      sync_status = 'sent'
    WHERE excluded.updated_at >= penyaluran_bantuan.updated_at
      AND penyaluran_bantuan.account_phone = excluded.account_phone
  `);

  const softDeleteStmt = {
    kebutuhan: db.prepare(`
      UPDATE kebutuhan
      SET deleted_at = ?, updated_at = ?
      WHERE client_id = ? AND account_phone = ? AND updated_at <= ?
    `),
    penerimaan: db.prepare(`
      UPDATE penerimaan_bantuan
      SET deleted_at = ?, updated_at = ?
      WHERE client_id = ? AND account_phone = ? AND updated_at <= ?
    `),
    penyaluran: db.prepare(`
      UPDATE penyaluran_bantuan
      SET deleted_at = ?, updated_at = ?
      WHERE client_id = ? AND account_phone = ? AND updated_at <= ?
    `),
  };

  /**
   * Aturan notifikasi (tidak dobel):
   * - LOKAL (di HP, langsung saat aksi): simpan kebutuhan, antrean offline,
   *   gagal sinkron, laporan diubah/dihapus, bantuan diterima, stok kritis.
   * - FCM (dari server, setelah data benar-benar diterima server): SATU pesan
   *   per sinkronisasi yang membawa data baru/berubah (FR-20). Jika ada
   *   kebutuhan urgensi tinggi, pesan yang sama dikirim di saluran prioritas
   *   tertinggi (FR-26). Penghapusan saja TIDAK dikirim lewat FCM karena sudah
   *   dikonfirmasi notifikasi lokal di HP.
   */
  function notifySyncResult(phone, { total, urgentNew, laporanChanged }) {
    if (total <= 0) return;

    let body;
    if (laporanChanged > 0 && laporanChanged === total) {
      body = `Perubahan ${laporanChanged} laporan tersimpan di server.`;
    } else {
      body = `${total} data diterima server`;
      if (urgentNew > 0) {
        body += `, termasuk ${urgentNew} kebutuhan berurgensi TINGGI`;
      }
      body += '.';
    }

    void notifier.notifyAccount(phone, {
      title: urgentNew > 0
        ? 'Kebutuhan Urgensi Tinggi Terkirim'
        : 'Sinkronisasi Berhasil',
      body,
      data: {
        type: laporanChanged > 0 || urgentNew > 0 ? 'riwayat' : 'sync',
        ...(urgentNew > 0 ? { urgent: '1' } : {}),
      },
      urgent: urgentNew > 0,
    });
  }

  app.post('/api/sync', requireAuth, validateSync, (req, res) => {
    const phone = req.user.phone;
    const kebutuhanList = Array.isArray(req.body?.kebutuhan)
      ? req.body.kebutuhan
      : [];
    const penerimaanList = Array.isArray(req.body?.penerimaan)
      ? req.body.penerimaan
      : [];
    const penyaluranList = Array.isArray(req.body?.penyaluran)
      ? req.body.penyaluran
      : [];
    const deletedInput =
      req.body?.deleted && typeof req.body.deleted === 'object'
        ? req.body.deleted
        : {};

    const now = Date.now();
    let syncedKebutuhan = 0;
    let syncedPenerimaan = 0;
    let syncedPenyaluran = 0;
    let syncedDeleted = 0;
    // Untuk push notification FCM (FR-20 & FR-25)
    let urgentNew = 0;
    let laporanChanged = 0;
    const findKebutuhan = db.prepare(
      'SELECT client_id FROM kebutuhan WHERE client_id = ? AND account_phone = ?'
    );

    db.exec('BEGIN');
    try {
      for (const item of kebutuhanList) {
        if (!item?.client_id || !item?.title) continue;
        const createdAt = Number(item.created_at) || now;
        const updatedAt = Number(item.updated_at) || createdAt;
        const existedBefore = Boolean(
          findKebutuhan.get(String(item.client_id), phone)
        );
        if (existedBefore) {
          laporanChanged++;
        } else if (
          String(item.urgency || '').toLowerCase() === 'tinggi' &&
          !parseOptionalTimestamp(item.deleted_at)
        ) {
          urgentNew++;
        }
        upsertKebutuhan.run(
          String(item.client_id),
          String(item.id || item.client_id),
          phone,
          String(item.title),
          Number(item.quantity) || 0,
          String(item.unit || 'unit'),
          String(item.urgency || 'sedang'),
          String(item.note || ''),
          item.has_photo ? 1 : 0,
          item.photo_path ? String(item.photo_path) : null,
          item.photo_url ? String(item.photo_url) : null,
          Number(item.latitude) || -0.9471,
          Number(item.longitude) || 100.4172,
          createdAt,
          updatedAt,
          parseOptionalTimestamp(item.deleted_at),
          String(item.posko_name || req.user.posko_name || 'Posko Demo')
        );
        syncedKebutuhan++;
      }

      for (const recv of penerimaanList) {
        if (!recv?.client_id || !recv?.jenis_barang) continue;
        const receivedAt = Number(recv.received_at) || now;
        const updatedAt = Number(recv.updated_at) || receivedAt;
        upsertPenerimaan.run(
          String(recv.client_id),
          String(recv.id || recv.client_id),
          phone,
          recv.kebutuhan_client_id ? String(recv.kebutuhan_client_id) : null,
          String(recv.jenis_barang),
          Number(recv.jumlah_diterima) || 0,
          String(recv.satuan || 'unit'),
          String(recv.catatan || ''),
          receivedAt,
          updatedAt,
          parseOptionalTimestamp(recv.deleted_at)
        );
        syncedPenerimaan++;
      }

      for (const dist of penyaluranList) {
        if (!dist?.client_id || !dist?.jenis_barang) continue;
        const tanggal = Number(dist.tanggal) || now;
        const updatedAt = Number(dist.updated_at) || tanggal;
        upsertPenyaluran.run(
          String(dist.client_id),
          String(dist.id || dist.client_id),
          phone,
          String(dist.nama_penerima || ''),
          String(dist.jenis_barang),
          Number(dist.jumlah) || 0,
          String(dist.satuan || 'unit'),
          dist.foto_path ? String(dist.foto_path) : null,
          dist.foto_url ? String(dist.foto_url) : null,
          tanggal,
          updatedAt,
          parseOptionalTimestamp(dist.deleted_at)
        );
        syncedPenyaluran++;
      }

      for (const entity of ['kebutuhan', 'penerimaan', 'penyaluran']) {
        const list = Array.isArray(deletedInput[entity])
          ? deletedInput[entity]
          : [];
        for (const entry of list) {
          const clientId =
            typeof entry === 'string' ? entry : entry?.client_id;
          if (!clientId) continue;
          const deletedAt =
            parseOptionalTimestamp(
              typeof entry === 'object' ? entry.deleted_at : null
            ) || now;
          const updatedAt =
            parseOptionalTimestamp(
              typeof entry === 'object' ? entry.updated_at : null
            ) || deletedAt;
          const result = softDeleteStmt[entity].run(
            deletedAt,
            updatedAt,
            String(clientId),
            phone,
            updatedAt
          );
          syncedDeleted += result.changes;
          if (entity === 'kebutuhan') laporanChanged += result.changes;
        }
      }

      db.prepare(
        `INSERT INTO sync_audit
          (account_phone, synced_at, kebutuhan_count, penerimaan_count, penyaluran_count)
         VALUES (?, ?, ?, ?, ?)`
      ).run(phone, now, syncedKebutuhan, syncedPenerimaan, syncedPenyaluran);

      db.exec('COMMIT');
    } catch (err) {
      db.exec('ROLLBACK');
      return res.status(500).json({
        ok: false,
        message: `Gagal menyimpan data sinkronisasi: ${err.message}`,
      });
    }

    const totalSynced = syncedKebutuhan + syncedPenerimaan + syncedPenyaluran;
    notifySyncResult(phone, {
      total: totalSynced,
      urgentNew,
      laporanChanged,
    });

    return res.json({
      ok: true,
      synced_at: now,
      push_enabled: notifier.enabled,
      summary: {
        kebutuhan: syncedKebutuhan,
        penerimaan: syncedPenerimaan,
        penyaluran: syncedPenyaluran,
        deleted: syncedDeleted,
        total: syncedKebutuhan + syncedPenerimaan + syncedPenyaluran,
      },
    });
  });

  // Pull sinkronisasi dua arah: ambil perubahan sejak timestamp `since` (termasuk soft-delete)
  app.get('/api/sync', requireAuth, (req, res) => {
    const rawSince = req.query.since;
    let since = 0;
    if (rawSince !== undefined && rawSince !== '') {
      const parsed = Number(rawSince);
      if (!Number.isFinite(parsed) || parsed < 0) {
        return res.status(400).json({
          ok: false,
          message: 'Parameter since harus berupa angka timestamp >= 0.',
        });
      }
      since = Math.trunc(parsed);
    }

    const phone = req.user.phone;
    const serverTime = Date.now();

    const kebutuhan = db
      .prepare(
        `SELECT * FROM kebutuhan
         WHERE account_phone = ? AND updated_at > ?
         ORDER BY updated_at ASC`
      )
      .all(phone, since);
    const penerimaan = db
      .prepare(
        `SELECT * FROM penerimaan_bantuan
         WHERE account_phone = ? AND updated_at > ?
         ORDER BY updated_at ASC`
      )
      .all(phone, since);
    const penyaluran = db
      .prepare(
        `SELECT * FROM penyaluran_bantuan
         WHERE account_phone = ? AND updated_at > ?
         ORDER BY updated_at ASC`
      )
      .all(phone, since);

    return res.json({
      ok: true,
      since,
      server_time: serverTime,
      data: {
        kebutuhan,
        penerimaan,
        penyaluran,
      },
    });
  });

  // --- UPLOAD & AKSES FOTO BUKTI (MAKS 1 MB, TERAUTENTIKASI) ---

  app.post('/api/uploads', requireAuth, (req, res) => {
    handlePhotoUploadFields(req, res, (err) => {
      if (err) {
        if (err instanceof multer.MulterError && err.code === 'LIMIT_FILE_SIZE') {
          return res.status(413).json({
            ok: false,
            message: 'Ukuran foto maksimal 1 MB.',
          });
        }
        return res.status(err.statusCode || 400).json({
          ok: false,
          message: err.message || 'Gagal memproses file foto.',
        });
      }

      const uploaded = req.files?.file?.[0] || req.files?.photo?.[0];
      if (!uploaded || !uploaded.buffer || uploaded.size === 0) {
        return res.status(400).json({
          ok: false,
          message: 'File foto wajib dikirim pada field "file" atau "photo".',
        });
      }

      const meta = resolveImageMeta(uploaded);
      if (!meta) {
        return res.status(400).json({
          ok: false,
          message: 'Format foto harus JPG, PNG, atau WEBP.',
        });
      }

      const filename = `${Date.now()}-${crypto.randomUUID()}${meta.ext}`;
      const targetPath = path.resolve(uploadDir, filename);

      try {
        fs.writeFileSync(targetPath, uploaded.buffer);
        const now = Date.now();
        db.prepare(
          `INSERT INTO uploads (filename, account_phone, mime_type, size, created_at)
           VALUES (?, ?, ?, ?, ?)`
        ).run(filename, req.user.phone, meta.mimeType, uploaded.size, now);

        return res.status(201).json({
          ok: true,
          file: {
            filename,
            mime_type: meta.mimeType,
            size: uploaded.size,
            url: `/uploads/${filename}`,
            created_at: now,
          },
        });
      } catch (writeErr) {
        if (fs.existsSync(targetPath)) {
          fs.unlinkSync(targetPath);
        }
        return res.status(500).json({
          ok: false,
          message: `Gagal menyimpan file foto: ${writeErr.message}`,
        });
      }
    });
  });

  app.get('/uploads/:filename', requireAuth, (req, res) => {
    const safeName = path.basename(req.params.filename || '');
    const record = db
      .prepare(
        'SELECT * FROM uploads WHERE filename = ? AND account_phone = ?'
      )
      .get(safeName, req.user.phone);

    if (!record) {
      return res
        .status(404)
        .json({ ok: false, message: 'Foto tidak ditemukan.' });
    }

    const filePath = path.resolve(uploadDir, safeName);
    if (!fs.existsSync(filePath)) {
      return res
        .status(404)
        .json({ ok: false, message: 'Berkas foto tidak tersedia di server.' });
    }

    res.type(record.mime_type);
    return res.sendFile(filePath);
  });

  // --- ENDPOINT INSPEKSI DATA PER ENTITAS & REKAP STOK ---

  app.get('/api/kebutuhan', requireAuth, (req, res) => {
    const rows = db
      .prepare(
        `SELECT * FROM kebutuhan
         WHERE account_phone = ? AND deleted_at IS NULL
         ORDER BY created_at DESC`
      )
      .all(req.user.phone);
    res.json({ ok: true, count: rows.length, data: rows });
  });

  app.delete('/api/kebutuhan/:clientId', requireAuth, (req, res) => {
    const now = Date.now();
    const result = db
      .prepare(
        `UPDATE kebutuhan
         SET deleted_at = ?, updated_at = ?
         WHERE client_id = ? AND account_phone = ? AND deleted_at IS NULL`
      )
      .run(now, now, req.params.clientId, req.user.phone);
    res.json({ ok: true, deleted: result.changes, deleted_at: now });
  });

  app.get('/api/penerimaan', requireAuth, (req, res) => {
    const rows = db
      .prepare(
        `SELECT * FROM penerimaan_bantuan
         WHERE account_phone = ? AND deleted_at IS NULL
         ORDER BY received_at DESC`
      )
      .all(req.user.phone);
    res.json({ ok: true, count: rows.length, data: rows });
  });

  app.delete('/api/penerimaan/:clientId', requireAuth, (req, res) => {
    const now = Date.now();
    const result = db
      .prepare(
        `UPDATE penerimaan_bantuan
         SET deleted_at = ?, updated_at = ?
         WHERE client_id = ? AND account_phone = ? AND deleted_at IS NULL`
      )
      .run(now, now, req.params.clientId, req.user.phone);
    res.json({ ok: true, deleted: result.changes, deleted_at: now });
  });

  app.get('/api/penyaluran', requireAuth, (req, res) => {
    const rows = db
      .prepare(
        `SELECT * FROM penyaluran_bantuan
         WHERE account_phone = ? AND deleted_at IS NULL
         ORDER BY tanggal DESC`
      )
      .all(req.user.phone);
    res.json({ ok: true, count: rows.length, data: rows });
  });

  app.delete('/api/penyaluran/:clientId', requireAuth, (req, res) => {
    const now = Date.now();
    const result = db
      .prepare(
        `UPDATE penyaluran_bantuan
         SET deleted_at = ?, updated_at = ?
         WHERE client_id = ? AND account_phone = ? AND deleted_at IS NULL`
      )
      .run(now, now, req.params.clientId, req.user.phone);
    res.json({ ok: true, deleted: result.changes, deleted_at: now });
  });

  app.get('/api/stok', requireAuth, (req, res) => {
    const received = db
      .prepare(
        'SELECT * FROM penerimaan_bantuan WHERE account_phone = ? AND deleted_at IS NULL'
      )
      .all(req.user.phone);
    const distributed = db
      .prepare(
        'SELECT * FROM penyaluran_bantuan WHERE account_phone = ? AND deleted_at IS NULL'
      )
      .all(req.user.phone);

    const byKey = new Map();
    const makeStockKey = (jenisBarang, satuan) => {
      const nama = String(jenisBarang || '').trim().toLowerCase();
      const unit = String(satuan || '').trim().toLowerCase() || 'unit';
      return `${nama}|${unit}`;
    };

    for (const r of received) {
      const satuan = String(r.satuan || '').trim() || 'unit';
      const key = makeStockKey(r.jenis_barang, satuan);
      const existing = byKey.get(key);
      if (!existing) {
        byKey.set(key, {
          nama: r.jenis_barang.trim(),
          satuan,
          total_diterima: Number(r.jumlah_diterima) || 0,
          total_tersalur: 0,
        });
      } else {
        existing.total_diterima += Number(r.jumlah_diterima) || 0;
      }
    }

    for (const d of distributed) {
      const key = makeStockKey(d.jenis_barang, d.satuan);
      const existing = byKey.get(key);
      if (existing) {
        existing.total_tersalur += Number(d.jumlah) || 0;
      }
    }

    const stok = Array.from(byKey.values()).map((s) => {
      const sisa = Math.max(0, s.total_diterima - s.total_tersalur);
      const kritis =
        s.total_diterima <= 0 ||
        sisa / s.total_diterima <= 0.2 ||
        sisa <= 5;
      return { ...s, sisa, kritis };
    });

    res.json({ ok: true, count: stok.length, data: stok });
  });

    app.use((err, _req, res, _next) => {
    console.error(err);
    const status = err.status || err.statusCode || 500;
    const message =
      status < 500 ? 'Format data tidak valid.' : 'Terjadi kesalahan di server.';
    res.status(status).json({ ok: false, message });
  });

  app.locals.db = db;
  return app;
}

module.exports = { createApp };
