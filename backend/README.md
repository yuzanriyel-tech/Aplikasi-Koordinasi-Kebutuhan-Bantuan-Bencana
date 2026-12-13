# PoskoSync Backend (REST API Node.js + Express + SQLite)

Backend REST API mandiri (data tanpa Firebase; Firebase hanya untuk push notification FCM) untuk aplikasi mobile **PoskoSync** sesuai PRD v2.0.
Menggunakan `node:sqlite` bawaan Node.js 22.5+/24+ sehingga tidak memerlukan kompilasi C++ (`node-gyp`).

## Cara Menjalankan Lokal
```bash
cd backend
npm install
npm start
```
Server aktif di `http://localhost:3000` (health check: `GET /api/health`).

## Cara Uji Otomatis API
```bash
cd backend
npm test
```

## Menghubungkan HP Android Fisik ke Server Lokal
1. **Lewat kabel USB (paling mudah & stabil):**
   ```bash
   adb reverse tcp:3000 tcp:3000
   ```
   Lalu jalankan Flutter dengan default `http://127.0.0.1:3000` (atau `--dart-define=API_BASE_URL=http://127.0.0.1:3000`).
2. **Lewat Wi-Fi lokal (HP & laptop satu jaringan):**
   Cek IP laptop (`ipconfig`), lalu jalankan:
   ```bash
   flutter run --dart-define=API_BASE_URL=http://<IP_LAPTOP>:3000
   ```
3. **Jika sudah deploy HTTPS (mis. Railway / Render):**
   ```bash
   flutter run --dart-define=API_BASE_URL=https://<domain-server-anda>
   ```

## Daftar Endpoint Utama
- `GET /api/health` — cek status server
- `POST /api/auth/register` — registrasi posko baru (password di-hash dengan `bcryptjs`)
- `POST /api/auth/login` — masuk & dapatkan Bearer token (auto-migrasi hash SHA-256 lama ke `bcrypt`)
- `GET /api/profile` & `PUT /api/profile` — lihat/perbarui profil posko
- `POST /api/sync` — push sinkronisasi batch (`kebutuhan`, `penerimaan`, `penyaluran`, `deleted`) anti-duplikat berdasarkan `client_id` + `updated_at`
- `GET /api/sync?since=<timestamp>` — pull perubahan dua arah sejak timestamp tertentu (termasuk data soft-delete)
- `POST /api/uploads` & `GET /uploads/:filename` — upload & akses foto bukti (JPG/PNG/WEBP, maks 1 MB, terautentikasi)
- `GET /api/kebutuhan`, `GET /api/penerimaan`, `GET /api/penyaluran`, `GET /api/stok` — inspeksi data aktif & rekap stok server
- `DELETE /api/kebutuhan/:clientId`, `DELETE /api/penerimaan/:clientId`, `DELETE /api/penyaluran/:clientId` — soft delete data per entitas

## Push Notification FCM (opsional)
Firebase hanya dipakai untuk mengirim notifikasi; seluruh data tetap di SQLite server ini.

1. Firebase console → Project settings → **Service accounts** → **Generate new private key**.
2. Simpan file JSON-nya sebagai `backend/firebase-service-account.json` (sudah masuk `.gitignore`, **jangan di-commit**).
3. Jalankan server dengan environment variable:
   ```bash
   # Windows PowerShell
   $env:FIREBASE_SERVICE_ACCOUNT="./firebase-service-account.json"; npm start
   # Git Bash / macOS / Linux
   FIREBASE_SERVICE_ACCOUNT=./firebase-service-account.json npm start
   ```
   Log `[FCM] Aktif untuk project ...` berarti siap. Tanpa variabel ini server tetap jalan normal, hanya tidak mengirim FCM.

Endpoint:
- `POST /api/fcm/token` `{ "fid": "..." }` (Bearer) — simpan Firebase Installation ID perangkat untuk akun yang login
- `DELETE /api/fcm/token` `{ "fid": "..." }` — lepas perangkat saat logout

Notifikasi yang dikirim server (setelah `POST /api/sync` berhasil):
| Kejadian | Judul | `type` |
| --- | --- | --- |
| Data diterima server (FR-20) | Sinkronisasi Berhasil | `sync` (atau `riwayat` jika ada perubahan laporan, FR-25) |
| Kebutuhan baru urgensi tinggi | Kebutuhan Urgensi Tinggi Terkirim | `riwayat` (+ `urgent=1`, prioritas tinggi) |

## Deploy ke Railway
1. Railway → New Project → Deploy from GitHub repo → pilih repo kelompok.
2. Service → Settings → **Root Directory** = `/backend`.
3. Klik kanan service → Attach volume → mount path `/data` (agar database & foto tidak hilang saat redeploy).
4. Variables:
   | Nama | Nilai |
   | --- | --- |
   | `DB_PATH` | `/data/poskosync_server.db` |
   | `UPLOAD_DIR` | `/data/uploads` |
   | `TOKEN_SECRET` | teks acak panjang (bukan nilai default) |
   | `FIREBASE_SERVICE_ACCOUNT_JSON` | seluruh isi file service account JSON |
5. Settings → Networking → **Generate Domain** → `https://xxxx.up.railway.app`.
6. Cek `https://xxxx.up.railway.app/api/health` dan log `[FCM] Aktif untuk project ...`.
7. Flutter: `flutter run --dart-define=API_BASE_URL=https://xxxx.up.railway.app`.
