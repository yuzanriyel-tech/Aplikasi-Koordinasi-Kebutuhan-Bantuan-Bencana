const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { createApp } = require('../src/app');

const FID = 'fid_perangkat_uji_1234567890';

/** Pengirim FCM palsu: mencatat pesan, tidak menghubungi Firebase. */
function makeFakeSender({ unregistered = [] } = {}) {
  const calls = [];
  const sender = async (message) => {
    calls.push(message);
    const responses = message.fids.map((fid) =>
      unregistered.includes(fid)
        ? {
            success: false,
            error: { code: 'messaging/installation-id-not-registered' },
          }
        : { success: true, messageId: `m-${fid}` }
    );
    return {
      successCount: responses.filter((r) => r.success).length,
      failureCount: responses.filter((r) => !r.success).length,
      responses,
    };
  };
  return { sender, calls };
}

async function startServer(pushSender) {
  const uploadDir = fs.mkdtempSync(path.join(os.tmpdir(), 'poskosync-fcm-'));
  const app = createApp(':memory:', { uploadDir, pushSender });
  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  const base = `http://127.0.0.1:${server.address().port}`;

  const login = await fetch(`${base}/api/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone: '081234567890', password: 'password123' }),
  }).then((r) => r.json());

  const headers = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${login.token}`,
  };
  const close = () =>
    new Promise((resolve) => server.close(resolve)).then(() =>
      fs.rmSync(uploadDir, { recursive: true, force: true })
    );
  return { app, base, headers, close };
}

function kebutuhan(clientId, overrides = {}) {
  const now = Date.now();
  return {
    client_id: clientId,
    id: clientId,
    title: 'Air Mineral',
    quantity: 10,
    unit: 'dus',
    urgency: 'sedang',
    note: '',
    latitude: -0.9471,
    longitude: 100.4172,
    created_at: now,
    updated_at: now,
    ...overrides,
  };
}

test('FCM: daftar perangkat, notifikasi sinkronisasi, urgensi tinggi, dan logout', async () => {
  const { sender, calls } = makeFakeSender();
  const { app, base, headers, close } = await startServer(sender);

  try {
    // Wajib login untuk mendaftarkan perangkat
    const noAuth = await fetch(`${base}/api/fcm/token`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ fid: FID }),
    });
    assert.equal(noAuth.status, 401);

    // FID tidak valid ditolak
    const bad = await fetch(`${base}/api/fcm/token`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ fid: '' }),
    });
    assert.equal(bad.status, 400);

    // Daftar perangkat (dua kali tetap satu baris)
    for (let i = 0; i < 2; i++) {
      const reg = await fetch(`${base}/api/fcm/token`, {
        method: 'POST',
        headers,
        body: JSON.stringify({ fid: FID }),
      });
      assert.equal(reg.status, 200);
      const regData = await reg.json();
      assert.equal(regData.push_enabled, true);
    }
    const rows = app.locals.db
      .prepare('SELECT * FROM device_tokens WHERE account_phone = ?')
      .all('081234567890');
    assert.equal(rows.length, 1);

    // Sync 1 kebutuhan biasa + 1 urgensi tinggi -> SATU notifikasi saja,
    // di saluran prioritas tertinggi karena ada urgensi tinggi.
    await fetch(`${base}/api/sync`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        kebutuhan: [
          kebutuhan('keb-1'),
          kebutuhan('keb-2', { urgency: 'tinggi', title: 'Obat-obatan' }),
        ],
      }),
    });
    assert.equal(calls.length, 1);
    assert.deepEqual(calls[0].fids, [FID]);
    assert.equal(calls[0].notification.title, 'Kebutuhan Urgensi Tinggi Terkirim');
    assert.match(calls[0].notification.body, /2 data diterima server/);
    assert.match(calls[0].notification.body, /1 kebutuhan berurgensi TINGGI/);
    assert.equal(calls[0].data.type, 'riwayat');
    assert.equal(calls[0].data.urgent, '1');
    assert.equal(calls[0].android.priority, 'high');
    assert.equal(calls[0].android.notification.channelId, 'poskosync_critical');
    assert.equal(calls[0].android.notification.priority, 'max');

    // Sync biasa -> "Sinkronisasi Berhasil" di saluran push biasa
    await fetch(`${base}/api/sync`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ kebutuhan: [kebutuhan('keb-4')] }),
    });
    assert.equal(calls.length, 2);
    assert.equal(calls[1].notification.title, 'Sinkronisasi Berhasil');
    assert.equal(calls[1].data.type, 'sync');
    assert.equal(calls[1].android.notification.channelId, 'poskosync_push');

    // Laporan diperbarui -> 1 notifikasi, tujuan riwayat, tanpa urgensi ulang
    await fetch(`${base}/api/sync`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        kebutuhan: [
          kebutuhan('keb-2', {
            urgency: 'tinggi',
            note: 'Situasi berubah',
            updated_at: Date.now() + 1000,
          }),
        ],
      }),
    });
    assert.equal(calls.length, 3);
    assert.equal(calls[2].data.type, 'riwayat');
    assert.match(calls[2].notification.body, /laporan tersimpan/);

    // Hanya penghapusan -> TIDAK ada FCM (cukup notifikasi lokal di HP)
    const delOnly = await fetch(`${base}/api/sync`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        deleted: {
          kebutuhan: [
            {
              client_id: 'keb-1',
              deleted_at: Date.now() + 5000,
              updated_at: Date.now() + 5000,
            },
          ],
        },
      }),
    });
    assert.equal((await delOnly.json()).summary.deleted, 1);
    assert.equal(calls.length, 3);

    // Sync kosong -> tidak ada notifikasi
    await fetch(`${base}/api/sync`, {
      method: 'POST',
      headers,
      body: JSON.stringify({}),
    });
    assert.equal(calls.length, 3);

    // Logout: hapus perangkat -> sync berikutnya tidak mengirim notifikasi
    const del = await fetch(`${base}/api/fcm/token`, {
      method: 'DELETE',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ fid: FID }),
    });
    assert.equal((await del.json()).deleted, 1);
    await fetch(`${base}/api/sync`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ kebutuhan: [kebutuhan('keb-3')] }),
    });
    assert.equal(calls.length, 3);
  } finally {
    await close();
  }
});

test('FCM: FID yang sudah tidak terdaftar otomatis dihapus', async () => {
  const { sender } = makeFakeSender({ unregistered: [FID] });
  const { app, base, headers, close } = await startServer(sender);
  try {
    await fetch(`${base}/api/fcm/token`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ fid: FID }),
    });
    await fetch(`${base}/api/sync`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ kebutuhan: [kebutuhan('keb-x')] }),
    });
    await new Promise((r) => setImmediate(r));
    const count = app.locals.db
      .prepare('SELECT COUNT(*) AS n FROM device_tokens')
      .get().n;
    assert.equal(count, 0);
  } finally {
    await close();
  }
});

test('FCM: tanpa kredensial Firebase, server tetap jalan & push_enabled false', async () => {
  const { base, headers, close } = await startServer(null);
  try {
    const reg = await fetch(`${base}/api/fcm/token`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ fid: FID }),
    });
    assert.equal((await reg.json()).push_enabled, false);
    const sync = await fetch(`${base}/api/sync`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ kebutuhan: [kebutuhan('keb-y')] }),
    });
    assert.equal(sync.status, 200);
  } finally {
    await close();
  }
});

test('FCM: kredensial dibaca dari FIREBASE_SERVICE_ACCOUNT_JSON (Railway)', () => {
  const { loadServiceAccount } = require('../src/fcm');
  const backup = { ...process.env };
  try {
    delete process.env.FIREBASE_SERVICE_ACCOUNT;
    delete process.env.GOOGLE_APPLICATION_CREDENTIALS;
    process.env.FIREBASE_SERVICE_ACCOUNT_JSON = JSON.stringify({
      project_id: 'notifikasi-uji',
      private_key: '-----BEGIN PRIVATE KEY-----\nabc\n-----END PRIVATE KEY-----\n',
    });
    const sa = loadServiceAccount();
    assert.equal(sa.project_id, 'notifikasi-uji');
    assert.match(sa.private_key, /\n/);

    process.env.FIREBASE_SERVICE_ACCOUNT_JSON = 'bukan json';
    assert.equal(loadServiceAccount(), null);

    delete process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
    assert.equal(loadServiceAccount(), null);
  } finally {
    process.env = backup;
  }
});
