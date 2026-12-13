const fs = require('node:fs');
const path = require('node:path');

function loadServiceAccount() {
  const rawJson = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
  if (rawJson && rawJson.trim()) {
    try {
      return JSON.parse(rawJson);
    } catch (err) {
      console.warn(`[FCM] FIREBASE_SERVICE_ACCOUNT_JSON bukan JSON valid: ${err.message}`);
      return null;
    }
  }

  const defaultFile = path.join(__dirname, '..', 'firebase-service-account.json');
  const credPath =
    process.env.FIREBASE_SERVICE_ACCOUNT ||
    process.env.GOOGLE_APPLICATION_CREDENTIALS ||
    (fs.existsSync(defaultFile) ? defaultFile : '');
  if (!credPath) return null;

  const resolved = path.resolve(credPath);
  if (!fs.existsSync(resolved)) {
    console.warn(`[FCM] File service account tidak ditemukan: ${resolved}`);
    return null;
  }
  try {
    return JSON.parse(fs.readFileSync(resolved, 'utf8'));
  } catch (err) {
    console.warn(`[FCM] File service account tidak valid: ${err.message}`);
    return null;
  }
}

function createFirebaseSender() {
  const serviceAccount = loadServiceAccount();
  if (!serviceAccount) {
    console.log('[FCM] Kredensial Firebase belum diatur, push notification dilewati.');
    return null;
  }

  try {
    const { initializeApp, cert, getApps } = require('firebase-admin/app');
    const { getMessaging } = require('firebase-admin/messaging');
    const app =
      getApps().find((a) => a.name === 'poskosync-fcm') ||
      initializeApp({ credential: cert(serviceAccount) }, 'poskosync-fcm');
    const messaging = getMessaging(app);
    console.log(`[FCM] Aktif untuk project ${serviceAccount.project_id}`);
    return (message) => messaging.sendEachForMulticast(message);
  } catch (err) {
    console.warn(`[FCM] Gagal inisialisasi firebase-admin: ${err.message}`);
    return null;
  }
}

function createNotifier(db, sender = createFirebaseSender()) {
  const listFids = db.prepare(
    'SELECT fid FROM device_tokens WHERE account_phone = ?'
  );
  const deleteFid = db.prepare('DELETE FROM device_tokens WHERE fid = ?');

  async function notifyAccount(phone, { title, body, data = {}, urgent = false }) {
    if (!sender) return { sent: 0, skipped: true };
    const fids = listFids.all(phone).map((row) => row.fid);
    if (fids.length === 0) return { sent: 0, skipped: true };

    const stringData = {};
    for (const [key, value] of Object.entries(data)) {
      stringData[key] = String(value);
    }

    try {
      const res = await sender({
        fids,
        notification: { title, body },
        data: stringData,
        android: {
          priority: 'high',
          notification: {
            channelId: urgent ? 'poskosync_critical' : 'poskosync_push',
            priority: 'max',
            visibility: 'public',
            defaultSound: true,
            defaultVibrateTimings: true,
          },
        },
      });

      (res?.responses || []).forEach((r, i) => {
        const code = r?.error?.code || '';
        if (!r?.success && code.includes('not-registered')) {
          deleteFid.run(fids[i]);
        }
      });
      return { sent: res?.successCount ?? 0, skipped: false };
    } catch (err) {
      console.warn(`[FCM] Gagal mengirim notifikasi: ${err.message}`);
      return { sent: 0, skipped: false, error: err.message };
    }
  }

  return { enabled: Boolean(sender), notifyAccount };
}

module.exports = { createNotifier, createFirebaseSender, loadServiceAccount };
