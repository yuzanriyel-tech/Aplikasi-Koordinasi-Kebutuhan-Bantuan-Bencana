# PoskoSync — Aplikasi Koordinasi Kebutuhan Bantuan Bencana

**PoskoSync** adalah aplikasi mobile Android berpendekatan **offline-first** yang dibangun dengan **Flutter** dan **REST API Node.js + Express + SQLite** untuk membantu koordinator dan relawan **Posko Bencana** mencatat kebutuhan bantuan, mengelola antrean saat jaringan terputus, menyinkronkan data otomatis ke server secara anti-duplikat, mencatat penerimaan bantuan masuk, serta mendistribusikan bantuan kepada warga dengan perhitungan stok real-time.

---

## Alur Utama Aplikasi (6 Langkah)

1. **Daftar & Masuk Posko** — Registrasi/login akun posko dan penentuan titik koordinat posko melalui GPS atau peta interaktif OpenStreetMap.
2. **Catat Kebutuhan & Antrean Offline** — Input kebutuhan bantuan beserta wajib foto kondisi lapangan via kamera (`<= 1 MB`) yang langsung tersimpan ke SQLite lokal berstatus `Pending`.
3. **Sinkronisasi Otomatis ke Server** — Pemantauan koneksi real-time dan pengiriman otomatis (foreground maupun background melalui `WorkManager`) ke REST API server secara idempoten (`unique ID`), disertai getar perangkat, log sinkronisasi, dan *push notification* **Firebase Cloud Messaging (FCM)**.
4. **Terima Bantuan** — Konfirmasi bantuan yang tiba dari daftar kebutuhan terkirim atau pencatatan bantuan masuk tambahan sehingga stok posko bertambah otomatis.
5. **Salurkan Bantuan ke Warga** — Pencatatan distribusi bantuan kepada warga lengkap dengan wajib foto bukti serah terima, pengurangan sisa stok otomatis, serta validasi & notifikasi peringatan kritis saat stok menipis (`<= 20%` atau `<= 5`) atau jumlah melebihi sisa stok.
6. **Pantau & Koreksi Riwayat** — Pencarian dan koreksi keterangan riwayat laporan (+ rekam ulang GPS), pemantauan Rekap Stok Posko per jenis dan satuan, serta pengelolaan riwayat penyaluran.

---

## Fitur Utama

- **Autentikasi, Profil & Peta Lokasi Posko** — Login/registrasi dengan persistensi sesi, isolasi data lokal per akun, peta interaktif OpenStreetMap (GPS + geser pin manual + fallback offline), serta status registrasi perangkat FCM.
- **Pencatatan & Manajemen Kebutuhan Bantuan (Offline-First)** — CRUD kebutuhan di SQLite lokal, filter (*Semua*, *Urgensi Tinggi*, *Pending*), kompresi foto kamera `<= 1 MB`, dan notifikasi lokal instan.
- **Antrean Data Offline & Pembaruan GPS** — Pengelompokan otomatis item `Pending` / `Gagal` berdasarkan prioritas urgensi, tombol **Perbarui GPS**, edit/batal sebelum terkirim, dan notifikasi pengingat antrean.
- **Sinkronisasi Otomatis, Log Jaringan & Push Notification Hybrid** — Sinkronisasi dua arah (*push & pull*) anti-duplikat ke server HTTPS, *background sync* saat aplikasi tertutup, *haptic feedback* (getar), layar Log Sinkronisasi, serta notifikasi *hybrid* (**FCM** dari server saat online dan **notifikasi lokal** untuk kejadian offline/instan).
- **Riwayat Laporan Terkirim & Pencatatan Terima Bantuan** — Pencarian laporan, detail dengan peta lokasi & foto, edit keterangan lapangan dengan perekaman ulang GPS otomatis, serta pencatatan bantuan masuk.
- **Rekap Stok Posko & Penyaluran Bantuan ke Warga** — Perhitungan stok otomatis per pasangan jenis barang dan satuan (`Total Diterima - Total Tersalur`, tidak pernah negatif), indikator *Aman / Stok Kritis*, riwayat penyaluran per tanggal, dan wajib foto serah terima.

---

## Tech Stack

| Kategori | Teknologi |
|---|---|
| **Mobile Framework** | Flutter SDK (Dart `>= 3.4.0`), Material Design (Flutter Widget murni) |
| **Database Lokal** | `sqflite`, `path`, `path_provider` (SQLite offline-first) |
| **Jaringan & Background Sync** | `http`, `connectivity_plus`, `workmanager` |
| **Peta, GPS & Kamera** | `flutter_map` (OpenStreetMap), `latlong2`, `geolocator`, `image_picker` |
| **Notifikasi Hybrid & Haptic** | `firebase_core`, `firebase_messaging` (FCM), `flutter_local_notifications`, `vibration` |
| **Backend REST API** | Node.js (`>= 22.5.0`), Express.js, `node:sqlite`, `bcryptjs`, `multer`, `firebase-admin`, `cors` |
| **Deployment Produksi** | Railway (HTTPS + Persistent Volume `/data`) |
| **Pengujian** | `flutter_test`, `flutter_lints`, `node --test` |

---

## Pembagian Tanggung Jawab Anggota Kelompok

Mata Kuliah: **Pemrograman Mobile**

| No | Nama | NIM | Modul & Tanggung Jawab Utama |
|---|---|---|---|
| 1 | **Salmia Afifah** | 2411523005 | **Modul A & Validasi Server** — Input, filter, detail, edit/hapus kebutuhan bantuan di SQLite lokal, foto kondisi lapangan via kamera, notifikasi lokal simpan, serta validasi input & error handling server REST API. |
| 2 | **Farrah Aulia** | 2411522040 | **Modul B & Pengujian UI/UX** — Pengelompokan antrean offline berdasarkan prioritas urgensi, filter antrean, edit/hapus sebelum kirim, pembaruan koordinat GPS antrean, notifikasi pengingat, serta pengujian UI/UX & fungsional. |
| 3 | **Nur Hazizah Welyazhari** | 2411522039 | **Modul C & Keamanan Auth Server** — Pemantauan koneksi real-time, otomasi sinkronisasi anti-duplikat & retry, layar Log Sinkronisasi, getar saat sukses, serta hash password (`bcrypt`), upload foto, dan sync dua arah pada server. |
| 4 | **Hana Rahmadini** | 2411523010 | **Modul D & Push Notification FCM** — Riwayat laporan terkirim, pencarian & detail dengan peta, edit keterangan + rekam ulang GPS, pencatatan Terima Bantuan penambah stok, serta integrasi Push Notification FCM (mobile & backend). |
| 5 | **Fazira Naysa** | 2411527001 | **Modul E, Pondasi Backend & Deploy** — Rekap Stok Posko otomatis, pencatatan & riwayat penyaluran ke warga dengan foto serah terima, validasi & notifikasi stok kritis, pondasi awal Backend REST API (Node.js/SQLite), integrasi database terpadu, deploy produksi Railway (HTTPS), serta build rilis APK. |

---

## Cara Menjalankan Proyek

### 1. Menjalankan Aplikasi Flutter
Secara bawaan aplikasi sudah terhubung ke server produksi HTTPS di Railway (`https://aplikasi-koordinasi-kebutuhan-bantuan-bencana-production.up.railway.app`).

```bash
flutter pub get
flutter run
```

Untuk mengarahkan ke server lokal (misalnya dengan USB `adb reverse tcp:3000 tcp:3000`):

```bash
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:3000
```

Akun demo bawaan untuk pengujian cepat:
- **Nomor Telepon:** `081234567890`
- **Password:** `password123`

### 2. Menjalankan Backend REST API Secara Lokal
Membutuhkan **Node.js >= 22.5.0**:

```bash
cd backend
npm install
npm start
```

Server lokal berjalan di `http://localhost:3000` (cek status di `GET /api/health`). Panduan lengkap konfigurasi FCM dan deployment Railway tersedia di [`backend/README.md`](backend/README.md).

### 3. Menjalankan Pengujian Otomatis

```bash
# Unit & Widget Test Flutter
flutter test

# End-to-End API, Auth & FCM Test Backend
cd backend
npm test
```
