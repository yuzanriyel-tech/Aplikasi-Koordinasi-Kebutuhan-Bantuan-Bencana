const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { createApp } = require('../src/app');

function makeTempUploadDir() {
  return fs.mkdtempSync(path.join(os.tmpdir(), 'poskosync-uploads-'));
}

test('PoskoSync REST API end-to-end: bcrypt auth, sync anti-duplikat, pull sync, soft delete, stok, dan upload foto', async () => {
  const uploadDir = makeTempUploadDir();
  const app = createApp(':memory:', { uploadDir });
  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  const { port } = server.address();
  const base = `http://127.0.0.1:${port}`;

  try {
    // 1. Health check
    const healthRes = await fetch(`${base}/api/health`);
    assert.equal(healthRes.status, 200);
    const health = await healthRes.json();
    assert.equal(health.ok, true);

    // 2. Login akun demo default & verifikasi hash di DB adalah bcrypt ($2...)
    const loginRes = await fetch(`${base}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        phone: '081234567890',
        password: 'password123',
      }),
    });
    assert.equal(loginRes.status, 200);
    const loginData = await loginRes.json();
    assert.equal(loginData.ok, true);
    assert.ok(loginData.token);

    const demoRow = app.locals.db
      .prepare('SELECT password_hash FROM accounts WHERE phone = ?')
      .get('081234567890');
    assert.match(demoRow.password_hash, /^\$2[aby]\$/);

    const authHeaders = {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${loginData.token}`,
    };

    // 3. Register ala Flutter (mengirim SHA-256 password_hash), lalu login via password polos & password_hash
    const clientSha = crypto
      .createHash('sha256')
      .update('rahasia123')
      .digest('hex');
    const regRes = await fetch(`${base}/api/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        name: 'Petugas Uji',
        phone: '089911223344',
        password_hash: clientSha,
        posko_name: 'Posko Melati',
        latitude: -0.95,
        longitude: 100.42,
      }),
    });
    assert.equal(regRes.status, 201);
    const regData = await regRes.json();
    assert.ok(regData.token);

    const regRow = app.locals.db
      .prepare('SELECT password_hash FROM accounts WHERE phone = ?')
      .get('089911223344');
    assert.match(regRow.password_hash, /^\$2[aby]\$/);
    assert.notEqual(regRow.password_hash, clientSha);

    const loginOtherPlain = await fetch(`${base}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        phone: '089911223344',
        password: 'rahasia123',
      }),
    });
    assert.equal(loginOtherPlain.status, 200);

    // Uji konflik nomor ganda
    const dupRegRes = await fetch(`${base}/api/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        name: 'Duplikat',
        phone: '089911223344',
        password: 'password123',
        posko_name: 'Posko Lain',
      }),
    });
    assert.equal(dupRegRes.status, 409);

    // 4. Upload foto valid (PNG <= 1 MB) & validasi error upload
    const unauthUpload = await fetch(`${base}/api/uploads`, {
      method: 'POST',
    });
    assert.equal(unauthUpload.status, 401);

    const pngBytes = Buffer.from(
      '89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c489',
      'hex'
    );
    const validForm = new FormData();
    validForm.append(
      'file',
      new Blob([pngBytes], { type: 'image/png' }),
      'bukti.png'
    );
    const uploadRes = await fetch(`${base}/api/uploads`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${loginData.token}` },
      body: validForm,
    });
    assert.equal(uploadRes.status, 201);
    const uploadJson = await uploadRes.json();
    assert.equal(uploadJson.ok, true);
    assert.match(uploadJson.file.url, /^\/uploads\/.+\.png$/);

    // Ambil foto oleh pemilik -> 200, oleh posko lain -> 404
    const getPhotoOwner = await fetch(`${base}${uploadJson.file.url}`, {
      headers: { Authorization: `Bearer ${loginData.token}` },
    });
    assert.equal(getPhotoOwner.status, 200);
    const downloaded = Buffer.from(await getPhotoOwner.arrayBuffer());
    assert.deepEqual(downloaded, pngBytes);

    const getPhotoOther = await fetch(`${base}${uploadJson.file.url}`, {
      headers: { Authorization: `Bearer ${regData.token}` },
    });
    assert.equal(getPhotoOther.status, 404);

    // Tolak format non-gambar (400) dan file > 1 MB (413)
    const badMimeForm = new FormData();
    badMimeForm.append(
      'file',
      new Blob(['hello'], { type: 'text/plain' }),
      'note.txt'
    );
    const badMimeRes = await fetch(`${base}/api/uploads`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${loginData.token}` },
      body: badMimeForm,
    });
    assert.equal(badMimeRes.status, 400);

    const bigBuffer = Buffer.alloc(1024 * 1024 + 64, 1);
    const bigForm = new FormData();
    bigForm.append(
      'file',
      new Blob([bigBuffer], { type: 'image/jpeg' }),
      'besar.jpg'
    );
    const bigRes = await fetch(`${base}/api/uploads`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${loginData.token}` },
      body: bigForm,
    });
    assert.equal(bigRes.status, 413);

    // 5. Sync batch pertama (dengan photo_url hasil upload)
    const now = Date.now();
    const syncPayload = {
      kebutuhan: [
        {
          id: '101',
          client_id: 'need-unique-101',
          title: 'Beras',
          quantity: 50,
          unit: 'kg',
          urgency: 'tinggi',
          note: 'Tahap 1',
          has_photo: 1,
          photo_url: uploadJson.file.url,
          latitude: -0.9471,
          longitude: 100.4172,
          created_at: now,
          updated_at: now,
          posko_name: 'Posko Demo',
        },
      ],
      penerimaan: [
        {
          id: 'r-101',
          client_id: 'recv-unique-101',
          kebutuhan_client_id: 'need-unique-101',
          jenis_barang: 'Beras',
          jumlah_diterima: 50,
          satuan: 'kg',
          catatan: 'Dari BPBD',
          received_at: now,
          updated_at: now,
        },
      ],
      penyaluran: [
        {
          id: 'd-101',
          client_id: 'dist-unique-101',
          nama_penerima: 'Siti Aminah',
          jenis_barang: 'Beras',
          jumlah: 42,
          satuan: 'kg',
          foto_url: uploadJson.file.url,
          tanggal: now,
          updated_at: now,
        },
      ],
    };

    const sync1 = await fetch(`${base}/api/sync`, {
      method: 'POST',
      headers: authHeaders,
      body: JSON.stringify(syncPayload),
    });
    assert.equal(sync1.status, 200);

    // 6. Kirim ulang payload client_id yang SAMA -> tetap 1 baris (anti-duplikat)
    const sync2 = await fetch(`${base}/api/sync`, {
      method: 'POST',
      headers: authHeaders,
      body: JSON.stringify({
        ...syncPayload,
        kebutuhan: [
          {
            ...syncPayload.kebutuhan[0],
            note: 'Tahap 1 diperbarui',
            updated_at: now + 1000,
          },
        ],
      }),
    });
    assert.equal(sync2.status, 200);

    const kebRes = await fetch(`${base}/api/kebutuhan`, {
      headers: authHeaders,
    });
    const kebData = await kebRes.json();
    assert.equal(kebData.count, 1);
    assert.equal(kebData.data[0].note, 'Tahap 1 diperbarui');
    assert.equal(kebData.data[0].photo_url, uploadJson.file.url);

    // 7. Pull sync dua arah (GET /api/sync)
    const pullAllRes = await fetch(`${base}/api/sync?since=0`, {
      headers: authHeaders,
    });
    assert.equal(pullAllRes.status, 200);
    const pullAll = await pullAllRes.json();
    assert.equal(pullAll.ok, true);
    assert.equal(pullAll.data.kebutuhan.length, 1);
    assert.equal(pullAll.data.penerimaan.length, 1);
    assert.equal(pullAll.data.penyaluran.length, 1);

    const badSince = await fetch(`${base}/api/sync?since=-5`, {
      headers: authHeaders,
    });
    assert.equal(badSince.status, 400);

    // 8. Cek rekap stok (50 - 42 = 8 kg -> kritis true)
    const stokRes = await fetch(`${base}/api/stok`, {
      headers: authHeaders,
    });
    const stokData = await stokRes.json();
    assert.equal(stokData.count, 1);
    assert.equal(stokData.data[0].total_diterima, 50);
    assert.equal(stokData.data[0].total_tersalur, 42);
    assert.equal(stokData.data[0].sisa, 8);
    assert.equal(stokData.data[0].kritis, true);

    // 9. Soft delete lewat endpoint DELETE & lewat POST /api/sync deleted
    const delKebRes = await fetch(`${base}/api/kebutuhan/need-unique-101`, {
      method: 'DELETE',
      headers: authHeaders,
    });
    assert.equal(delKebRes.status, 200);
    const delKebJson = await delKebRes.json();
    assert.equal(delKebJson.deleted, 1);
    assert.ok(delKebJson.deleted_at);

    // GET /api/kebutuhan aktif menjadi 0, tapi GET /api/sync tetap membawa tombstone deleted_at
    const kebAfterDel = await fetch(`${base}/api/kebutuhan`, {
      headers: authHeaders,
    });
    const kebAfterDelJson = await kebAfterDel.json();
    assert.equal(kebAfterDelJson.count, 0);

    const syncDelRes = await fetch(`${base}/api/sync`, {
      method: 'POST',
      headers: authHeaders,
      body: JSON.stringify({
        deleted: {
          penyaluran: [
            {
              client_id: 'dist-unique-101',
              deleted_at: now + 5000,
              updated_at: now + 5000,
            },
          ],
        },
      }),
    });
    assert.equal(syncDelRes.status, 200);
    const syncDelJson = await syncDelRes.json();
    assert.equal(syncDelJson.summary.deleted, 1);

    // Pull incremental sejak `now + 2000` hanya mengembalikan penyaluran yang di-soft-delete
    const pullDeltaRes = await fetch(`${base}/api/sync?since=${now + 2000}`, {
      headers: authHeaders,
    });
    const pullDelta = await pullDeltaRes.json();
    assert.equal(pullDelta.data.penyaluran.length, 1);
    assert.ok(pullDelta.data.penyaluran[0].deleted_at);

    // Setelah penyaluran di-soft-delete, stok tersalur kembali 0 & sisa 50
    const stokAfterDelRes = await fetch(`${base}/api/stok`, {
      headers: authHeaders,
    });
    const stokAfterDel = await stokAfterDelRes.json();
    assert.equal(stokAfterDel.data[0].total_tersalur, 0);
    assert.equal(stokAfterDel.data[0].sisa, 50);
    assert.equal(stokAfterDel.data[0].kritis, false);
  } finally {
    server.close();
    app.locals.db.close();
    fs.rmSync(uploadDir, { recursive: true, force: true });
  }
});

test('Auto-migrasi akun SHA-256 lama ke bcrypt saat login berhasil', async () => {
  const uploadDir = makeTempUploadDir();
  const app = createApp(':memory:', { uploadDir });
  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  const { port } = server.address();
  const base = `http://127.0.0.1:${port}`;

  try {
    const legacyHash = crypto
      .createHash('sha256')
      .update('sandilama')
      .digest('hex');
    const now = Date.now();
    app.locals.db
      .prepare(
        `INSERT INTO accounts
          (phone, name, posko_name, password_hash, latitude, longitude, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .run(
        '081111222233',
        'Akun Lama',
        'Posko Lama',
        legacyHash,
        -0.94,
        100.41,
        now,
        now
      );

    const loginRes = await fetch(`${base}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        phone: '081111222233',
        password: 'sandilama',
      }),
    });
    assert.equal(loginRes.status, 200);

    const migratedRow = app.locals.db
      .prepare('SELECT password_hash FROM accounts WHERE phone = ?')
      .get('081111222233');
    assert.match(migratedRow.password_hash, /^\$2[aby]\$/);
    assert.notEqual(migratedRow.password_hash, legacyHash);
  } finally {
    server.close();
    app.locals.db.close();
    fs.rmSync(uploadDir, { recursive: true, force: true });
  }
});
