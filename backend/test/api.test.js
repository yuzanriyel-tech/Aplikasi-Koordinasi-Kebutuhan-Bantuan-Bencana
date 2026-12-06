const test = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');

test('PoskoSync REST API end-to-end: auth, sync anti-duplikat client_id, dan rekap stok', async () => {
  const app = createApp(':memory:');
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

    // 2. Login akun demo default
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

    const authHeaders = {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${loginData.token}`,
    };

    // 3. Register akun baru & uji konflik nomor ganda
    const regRes = await fetch(`${base}/api/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        name: 'Petugas Uji',
        phone: '089911223344',
        password: 'password123',
        posko_name: 'Posko Melati',
        latitude: -0.95,
        longitude: 100.42,
      }),
    });
    assert.equal(regRes.status, 201);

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

    // 4. Sync batch pertama (kebutuhan + penerimaan + penyaluran)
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

    // 5. Kirim ulang payload client_id yang SAMA -> harus tetap 1 baris (anti-duplikat!)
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

    // 6. Cek perhitungan rekap stok di server (50 - 42 = 8 kg -> kritis true karena 16% <= 20%)
    const stokRes = await fetch(`${base}/api/stok`, {
      headers: authHeaders,
    });
    const stokData = await stokRes.json();
    assert.equal(stokData.count, 1);
    assert.equal(stokData.data[0].total_diterima, 50);
    assert.equal(stokData.data[0].total_tersalur, 42);
    assert.equal(stokData.data[0].sisa, 8);
    assert.equal(stokData.data[0].kritis, true);
  } finally {
    server.close();
    app.locals.db.close();
  }
});
