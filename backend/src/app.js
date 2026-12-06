const express = require('express');
const cors = require('cors');
const { openDatabase, hashPassword } = require('./db');
const { signToken, requireAuth } = require('./auth');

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

function createApp(dbPath) {
  const db = openDatabase(dbPath);
  const app = express();

  app.use(cors());
  app.use(express.json({ limit: '5mb' }));

  app.get('/api/health', (_req, res) => {
    res.json({
      ok: true,
      service: 'PoskoSync REST API',
      version: '1.0.0',
      timestamp: Date.now(),
    });
  });

  // --- MODUL DASAR: AUTENTIKASI & PROFIL ---

  app.post('/api/auth/register', (req, res) => {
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
    const finalHash = password_hash
      ? String(password_hash)
      : password
        ? hashPassword(password)
        : '';

    if (!cleanPhone || !cleanName || !cleanPosko || !finalHash) {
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
    const candidateHash = password_hash
      ? String(password_hash)
      : password
        ? hashPassword(password)
        : '';

    const account = db
      .prepare('SELECT * FROM accounts WHERE phone = ?')
      .get(cleanPhone);

    if (!account || account.password_hash !== candidateHash) {
      return res.status(401).json({
        ok: false,
        message: 'Nomor telepon atau password salah.',
      });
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

  // --- MODUL C: SINKRONISASI BATCH ANTI-DUPLIKAT (UNIQUE client_id) ---

  const upsertKebutuhan = db.prepare(`
    INSERT INTO kebutuhan (
      client_id, id, account_phone, title, quantity, unit, urgency,
      note, has_photo, photo_path, latitude, longitude,
      created_at, updated_at, sync_status, posko_name
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'sent', ?)
    ON CONFLICT(client_id) DO UPDATE SET
      title = excluded.title,
      quantity = excluded.quantity,
      unit = excluded.unit,
      urgency = excluded.urgency,
      note = excluded.note,
      has_photo = excluded.has_photo,
      photo_path = excluded.photo_path,
      latitude = excluded.latitude,
      longitude = excluded.longitude,
      updated_at = excluded.updated_at,
      sync_status = 'sent',
      posko_name = excluded.posko_name
    WHERE excluded.updated_at >= kebutuhan.updated_at
  `);

  const upsertPenerimaan = db.prepare(`
    INSERT INTO penerimaan_bantuan (
      client_id, id, account_phone, kebutuhan_client_id,
      jenis_barang, jumlah_diterima, satuan, catatan,
      received_at, updated_at, sync_status
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'sent')
    ON CONFLICT(client_id) DO UPDATE SET
      kebutuhan_client_id = excluded.kebutuhan_client_id,
      jenis_barang = excluded.jenis_barang,
      jumlah_diterima = excluded.jumlah_diterima,
      satuan = excluded.satuan,
      catatan = excluded.catatan,
      updated_at = excluded.updated_at,
      sync_status = 'sent'
    WHERE excluded.updated_at >= penerimaan_bantuan.updated_at
  `);

  const upsertPenyaluran = db.prepare(`
    INSERT INTO penyaluran_bantuan (
      client_id, id, account_phone, nama_penerima,
      jenis_barang, jumlah, satuan, foto_path,
      tanggal, updated_at, sync_status
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'sent')
    ON CONFLICT(client_id) DO UPDATE SET
      nama_penerima = excluded.nama_penerima,
      jenis_barang = excluded.jenis_barang,
      jumlah = excluded.jumlah,
      satuan = excluded.satuan,
      foto_path = excluded.foto_path,
      updated_at = excluded.updated_at,
      sync_status = 'sent'
    WHERE excluded.updated_at >= penyaluran_bantuan.updated_at
  `);

  app.post('/api/sync', requireAuth, (req, res) => {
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

    const now = Date.now();
    let syncedKebutuhan = 0;
    let syncedPenerimaan = 0;
    let syncedPenyaluran = 0;

    db.exec('BEGIN');
    try {
      for (const item of kebutuhanList) {
        if (!item?.client_id || !item?.title) continue;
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
          Number(item.latitude) || -0.9471,
          Number(item.longitude) || 100.4172,
          Number(item.created_at) || now,
          Number(item.updated_at) || Number(item.created_at) || now,
          String(item.posko_name || req.user.posko_name || 'Posko Demo')
        );
        syncedKebutuhan++;
      }

      for (const recv of penerimaanList) {
        if (!recv?.client_id || !recv?.jenis_barang) continue;
        upsertPenerimaan.run(
          String(recv.client_id),
          String(recv.id || recv.client_id),
          phone,
          recv.kebutuhan_client_id ? String(recv.kebutuhan_client_id) : null,
          String(recv.jenis_barang),
          Number(recv.jumlah_diterima) || 0,
          String(recv.satuan || 'unit'),
          String(recv.catatan || ''),
          Number(recv.received_at) || now,
          Number(recv.updated_at) || Number(recv.received_at) || now
        );
        syncedPenerimaan++;
      }

      for (const dist of penyaluranList) {
        if (!dist?.client_id || !dist?.jenis_barang) continue;
        upsertPenyaluran.run(
          String(dist.client_id),
          String(dist.id || dist.client_id),
          phone,
          String(dist.nama_penerima || ''),
          String(dist.jenis_barang),
          Number(dist.jumlah) || 0,
          String(dist.satuan || 'unit'),
          dist.foto_path ? String(dist.foto_path) : null,
          Number(dist.tanggal) || now,
          Number(dist.updated_at) || Number(dist.tanggal) || now
        );
        syncedPenyaluran++;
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

    return res.json({
      ok: true,
      synced_at: now,
      summary: {
        kebutuhan: syncedKebutuhan,
        penerimaan: syncedPenerimaan,
        penyaluran: syncedPenyaluran,
        total: syncedKebutuhan + syncedPenerimaan + syncedPenyaluran,
      },
    });
  });

  // --- ENDPOINT INSPEKSI DATA PER ENTITAS & REKAP STOK ---

  app.get('/api/kebutuhan', requireAuth, (req, res) => {
    const rows = db
      .prepare(
        'SELECT * FROM kebutuhan WHERE account_phone = ? ORDER BY created_at DESC'
      )
      .all(req.user.phone);
    res.json({ ok: true, count: rows.length, data: rows });
  });

  app.delete('/api/kebutuhan/:clientId', requireAuth, (req, res) => {
    const result = db
      .prepare(
        'DELETE FROM kebutuhan WHERE client_id = ? AND account_phone = ?'
      )
      .run(req.params.clientId, req.user.phone);
    res.json({ ok: true, deleted: result.changes });
  });

  app.get('/api/penerimaan', requireAuth, (req, res) => {
    const rows = db
      .prepare(
        'SELECT * FROM penerimaan_bantuan WHERE account_phone = ? ORDER BY received_at DESC'
      )
      .all(req.user.phone);
    res.json({ ok: true, count: rows.length, data: rows });
  });

  app.delete('/api/penerimaan/:clientId', requireAuth, (req, res) => {
    const result = db
      .prepare(
        'DELETE FROM penerimaan_bantuan WHERE client_id = ? AND account_phone = ?'
      )
      .run(req.params.clientId, req.user.phone);
    res.json({ ok: true, deleted: result.changes });
  });

  app.get('/api/penyaluran', requireAuth, (req, res) => {
    const rows = db
      .prepare(
        'SELECT * FROM penyaluran_bantuan WHERE account_phone = ? ORDER BY tanggal DESC'
      )
      .all(req.user.phone);
    res.json({ ok: true, count: rows.length, data: rows });
  });

  app.delete('/api/penyaluran/:clientId', requireAuth, (req, res) => {
    const result = db
      .prepare(
        'DELETE FROM penyaluran_bantuan WHERE client_id = ? AND account_phone = ?'
      )
      .run(req.params.clientId, req.user.phone);
    res.json({ ok: true, deleted: result.changes });
  });

  app.get('/api/stok', requireAuth, (req, res) => {
    const received = db
      .prepare('SELECT * FROM penerimaan_bantuan WHERE account_phone = ?')
      .all(req.user.phone);
    const distributed = db
      .prepare('SELECT * FROM penyaluran_bantuan WHERE account_phone = ?')
      .all(req.user.phone);

    const byKey = new Map();
    for (const r of received) {
      const key = r.jenis_barang.trim().toLowerCase();
      const existing = byKey.get(key);
      if (!existing) {
        byKey.set(key, {
          nama: r.jenis_barang.trim(),
          satuan: r.satuan || 'unit',
          total_diterima: Number(r.jumlah_diterima) || 0,
          total_tersalur: 0,
        });
      } else {
        existing.total_diterima += Number(r.jumlah_diterima) || 0;
      }
    }

    for (const d of distributed) {
      const key = d.jenis_barang.trim().toLowerCase();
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

  app.locals.db = db;
  return app;
}

module.exports = { createApp };
