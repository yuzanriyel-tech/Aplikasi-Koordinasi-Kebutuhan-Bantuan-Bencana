# PoskoSync Backend (REST API Node.js + Express + SQLite)

Backend REST API mandiri (tanpa Firebase) untuk aplikasi mobile **PoskoSync** sesuai PRD v2.0.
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
