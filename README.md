# PoskoSync — Aplikasi Koordinasi Kebutuhan Bantuan Bencana

Aplikasi Android (Flutter) untuk **posko bencana**: mencatat kebutuhan bantuan, tetap bisa dipakai **tanpa internet** (offline-first), lalu **menyinkronkan otomatis** ke server mandiri begitu koneksi kembali. Dilengkapi pencatatan penerimaan & penyaluran bantuan dengan rekap stok otomatis.

Mata kuliah Pemrograman Mobile — Departemen Sistem Informasi, Universitas Andalas, 2026.

## Tim & pembagian modul
| Nama | NIM | Modul |
| --- | --- | --- |
| Nur Hazizah Welyazhari | 2411522039 | C — Otomasi Sinkronisasi ke Server |
| Farrah Aulia | 2411522040 | B — Antrean & Pengeditan Data Offline |
| Salmia Afifah | 2411523005 | A — Input Kebutuhan & Penyimpanan Lokal |
| Hana Rahmadini | 2411523010 | D — Riwayat Laporan & Penerimaan Bantuan, Push Notification FCM |
| Fazira Naysa | 2411527001 | E — Distribusi & Penyaluran Bantuan |

Modul Dasar (login, register, profil, lokasi GPS) dikerjakan bersama.

## Alur singkat
1. **Login** posko (sesi tersimpan, tidak perlu login ulang).
2. **Catat kebutuhan** (jenis, jumlah, urgensi, foto) → tersimpan di SQLite HP.
3. Data belum terkirim masuk **Antrean** (bisa diedit/dihapus, GPS bisa diperbarui).
4. Saat online, **sinkronisasi otomatis** ke REST API → status *Terkirim*, HP bergetar, notifikasi FCM dari server.
5. **Riwayat Laporan**: laporan terkirim bisa diedit/dihapus; **Catat Bantuan Masuk** menambah stok.
6. **Distribusi**: penyaluran ke warga mengurangi stok, peringatan saat stok kritis/tidak cukup.

## Teknologi
- **Flutter** (Material, tanpa framework UI pihak ketiga), **SQLite** (`sqflite`) untuk data lokal.
- **Backend mandiri**: Node.js + Express + SQLite (`node:sqlite`), autentikasi Bearer token, bcrypt, anti-duplikat `client_id`.
- **Perangkat**: GPS (`geolocator`), peta OpenStreetMap (`flutter_map`), kamera (`image_picker`, foto ≤ 1 MB), getar (`vibration`).
- **Notifikasi**: lokal (`flutter_local_notifications`) untuk kejadian di HP/offline; **Firebase Cloud Messaging** untuk konfirmasi dari server saat online. Firebase **hanya** dipakai untuk notifikasi, data tetap di server mandiri.

## Struktur folder
```
lib/
  data/       repository SQLite per entitas (kebutuhan, penerimaan, penyaluran, akun, log)
  models/     model data
  screens/    halaman per modul
  services/   API, notifikasi lokal, push FCM, lokasi
  state/      AppState (status jaringan & mesin sinkronisasi)
  widgets/    komponen UI bersama
  theme/      warna, teks, ukuran
backend/      REST API Node.js (lihat backend/README.md)
docs/         PRD
```

## Menjalankan (pengembangan)
Prasyarat: Flutter 3.44+, Node.js 22.5+, HP Android 7+ dengan Google Play services.

```bash
# 1. Dependensi
flutter pub get
cd backend && npm install && cd ..

# 2. Hubungkan Firebase (sekali per laptop, pilih project kelompok, centang android saja)
flutterfire configure

# 3. Server (terminal 1) — kunci service account TIDAK di-commit
cd backend
# PowerShell:
$env:FIREBASE_SERVICE_ACCOUNT="./firebase-service-account.json"; npm start

# 4. Aplikasi (terminal 2, HP via USB)
adb reverse tcp:3000 tcp:3000
flutter run
```
Akun demo: `081234567890` / `password123`.

Dengan server Railway (HTTPS):
```bash
flutter run --dart-define=API_BASE_URL=https://<alamat>.up.railway.app
flutter build apk --release --dart-define=API_BASE_URL=https://<alamat>.up.railway.app
```

## Pengujian
```bash
dart analyze
flutter test          # unit & widget test
cd backend && npm test  # API, FCM, token
```

## Dokumen
- PRD: `docs/PRD_PoskoSync_v2.docx`
- Panduan FCM: `PANDUAN_FCM.md`
- Backend & deploy Railway: `backend/README.md`
