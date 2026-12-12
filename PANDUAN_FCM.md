# Panduan Integrasi FCM — PoskoSync (Hana)

Keputusan tim: **notifikasi offline tetap lokal, notifikasi online pakai FCM**, penerima hanya akun posko (1 aktor).
Firebase hanya dipakai untuk notifikasi; data tetap di SQLite lokal dan server mandiri.

## Pembagian notifikasi
| Notifikasi | Jalur |
| --- | --- |
| FR-20 Sinkronisasi berhasil (data diterima server) | **FCM dari server** |
| FR-25 Perubahan riwayat laporan tersimpan di server | **FCM dari server** (digabung di notif sinkronisasi) |
| Kebutuhan baru urgensi TINGGI tercatat di server | **FCM dari server** (prioritas tinggi) |
| FR-05 akun dibuat / profil diperbarui | Lokal |
| FR-10 kebutuhan tersimpan, FR-15 pengingat antrean | Lokal |
| FR-30 stok kritis / stok tidak cukup, penyaluran tercatat | Lokal |
| Sinkronisasi gagal | Lokal |

Jika FCM belum aktif (HP tanpa Google Play / server tanpa kunci Firebase), notif "Sinkronisasi Berhasil" otomatis kembali ke notif lokal.

## File yang berubah
| File | Isi perubahan |
| --- | --- |
| lib/services/push_service.dart | BARU – izin, Installation ID, kirim/hapus ID ke server saat login/logout, pesan foreground/background/terminated, navigasi |
| lib/widgets/push_device_card.dart | BARU – kartu Installation ID + status terhubung server di halaman Profil |
| lib/main.dart | Firebase.initializeApp, background handler, navigatorKey, PushService.init |
| lib/services/notification_service.dart | +`showPushMessage()` & `onTap` (notif lokal bisa ditekan). Notif lama tidak diubah |
| lib/state/app_state.dart (Modul C) | Notif lokal "sinkronisasi berhasil" hanya jika FCM belum aktif (anti dobel) |
| lib/screens/profile_screen.dart | Menambah PushDeviceCard di bawah tombol Keluar |
| android/app/build.gradle.kts | minSdk = 24 |
| android/app/src/main/AndroidManifest.xml | 3 meta-data FCM |
| backend/src/fcm.js | BARU – pengirim FCM (firebase-admin, target FID) |
| backend/src/db.js | Tabel `device_tokens` |
| backend/src/app.js | `POST/DELETE /api/fcm/token`, kirim FCM setelah `/api/sync` berhasil |
| backend/test/fcm.test.js | BARU – 3 test FCM (pengirim palsu) |
| backend/package.json | + firebase-admin, test FCM |
| .gitignore, backend/.gitignore | Kunci service account tidak ikut ter-commit |

## Langkah (Flutter)
1. Salin isi zip ke root repo (timpa file lama).
2. `flutter pub add firebase_core firebase_messaging`
3. `flutterfire configure` → pilih project Firebase → centang HANYA android.
   Menghasilkan `lib/firebase_options.dart` & `android/app/google-services.json`.
   **Tanpa dua file ini app & `flutter test` tidak bisa jalan.**
4. `dart analyze` lalu `flutter test` (harus tetap lulus semua).
5. `flutter run` (jalankan ulang penuh). Izinkan notifikasi.

## Langkah (Backend)
1. `cd backend` → `npm install`
2. Firebase console → Project settings → Service accounts → Generate new private key → simpan sebagai `backend/firebase-service-account.json` (**jangan di-commit**).
3. Jalankan:
   - PowerShell: `$env:FIREBASE_SERVICE_ACCOUNT="./firebase-service-account.json"; npm start`
   - Git Bash: `FIREBASE_SERVICE_ACCOUNT=./firebase-service-account.json npm start`
   Muncul log `[FCM] Aktif untuk project ...`.
4. `npm test` → 6 test lulus.

## Deploy ke Railway
Lihat bagian "Deploy ke Railway" di backend/README.md. Kunci Firebase dimasukkan lewat variable `FIREBASE_SERVICE_ACCOUNT_JSON` (isi file JSON), bukan file.

## Cara uji end-to-end
1. HP colok USB: `adb reverse tcp:3000 tcp:3000` → `flutter run`.
2. Login (081234567890 / password123) → Profil: "Terhubung ke server: Ya".
3. Matikan internet HP → tambah kebutuhan urgensi **Tinggi** → nyalakan internet.
4. Setelah sinkron otomatis muncul 2 notif dari server: "Sinkronisasi Berhasil" & "Kebutuhan Urgensi Tinggi Terkirim".
5. Tekan notif → terbuka Log Sinkronisasi / Riwayat Laporan.
6. Ulangi dengan aplikasi di background dan tertutup (swipe dari recent apps).

## Uji manual dari Firebase console (sesuai modul)
Profil → salin Installation ID → Messaging → Send test message → Add an FID → Test.
Custom data `type`: `sync` (Log Sinkronisasi), `riwayat` (Riwayat Laporan), `penerimaan` (Penerimaan Bantuan), `antrean` (Antrean).

## Catatan
- Sesi login tidak disimpan, jadi notif yang ditekan saat app tertutup baru membuka halaman tujuan setelah login.
- `google-services.json` & `firebase_options.dart`: kalau tidak di-commit, setiap anggota harus `flutterfire configure` sendiri (dengan project Firebase yang sama) agar bisa build & test.
- Kunci service account backend **tidak boleh** di-commit dalam kondisi apa pun.

## Perbaikan tambahan (12 Desember 2026, hasil evaluasi)
| Perubahan | File | Modul |
| --- | --- | --- |
| Pop-up notifikasi (saluran prioritas tinggi) + ikon notifikasi tenda | notification_service.dart, AndroidManifest.xml, res/drawable/ic_stat_poskosync.png, res/raw/keep.xml, backend/src/fcm.js | FCM |
| Edit laporan di Riwayat ikut terkirim ke server | riwayat_laporan_page.dart | D |
| Penerimaan Bantuan tidak lagi "Terkirim" sebelum dikonfirmasi server | receive_aid_form_screen.dart | D |
| Kartu "Catat Bantuan Masuk" di Beranda | home_screen.dart | D |
| Data baru saat sudah online langsung tersinkron | app_state.dart | C |
| Data contoh palsu dihapus di HP & server (test tetap memakai data contoh di memori) | item/penerimaan/distribution_repository.dart, backend/src/db.js | A, D, E |
| Notifikasi "Disimpan Lokal" & "Antrean" tidak menumpuk (ID tetap) | notification_service.dart | A, B |
| Sesi login tersimpan (tidak login ulang) | auth_repository.dart, landing_screen.dart | Dasar |
| Overflow kartu kebutuhan/antrean | need_card.dart | A, B |
| Token login berlaku 30 hari + peringatan TOKEN_SECRET | backend/src/auth.js, backend/test/auth.test.js | C |
| HTTP biasa hanya untuk debug, rilis wajib HTTPS | AndroidManifest.xml (main & debug) | C |
| Nama aplikasi PoskoSync + ikon aplikasi | AndroidManifest.xml, flutter_launcher_icons.yaml, assets/icon/ | Semua |
| README utama & revisi PRD v2.1 (FCM) | README.md, docs/PRD_PoskoSync_v2.docx | Semua |

## Perapian alur (satu pintu per fungsi)
| Sebelum | Sesudah | File |
| --- | --- | --- |
| Beranda: ikon Terima Bantuan + kartu menuju halaman sama | Hanya kartu **Catat Bantuan Masuk** | home_screen.dart |
| Beranda: ikon Keluar + tombol Keluar Akun di Profil | Keluar hanya di **Profil** | home_screen.dart |
| Penerimaan: kebutuhan yang sudah diterima tetap muncul di daftar konfirmasi | Daftar **Menunggu bantuan datang** hanya berisi yang belum diterima penuh (dengan sisa) | penerimaan_bantuan_screen.dart |
| Form Terima terisi jumlah penuh walau sebagian sudah diterima | Terisi **sisa** yang belum diterima | receive_aid_form_screen.dart |
| Penerimaan & Distribusi: ikon Rekap Stok + banner menuju halaman sama | Hanya **banner** | penerimaan_bantuan_screen.dart, daftar_penyaluran_screen.dart |
| Rekap Stok: ikon Terima Bantuan (alur memutar) | Dihapus | rekap_stok_screen.dart |
| Detail Laporan: ikon Edit + tombol Edit Laporan | Hanya tombol **Edit Laporan** | detail_laporan_screen.dart |
| Detail Kebutuhan: "Tulis Catatan" tidak tersimpan ke mana pun | Dihapus (keterangan diubah lewat Edit) | detail_screen.dart, app_routes.dart, catatan_form_screen.dart (dihapus) |
| Riwayat Laporan: tidak terlihat apakah bantuan sudah datang | Status **Bantuan belum diterima / Diterima X dari Y / Bantuan sudah diterima** | riwayat_laporan_screen.dart |

## Penutupan celah alur (13 Desember 2026)
| Masalah | Sekarang | File |
| --- | --- | --- |
| Mengetuk banner/label Online-Offline mengubah status secara manual (sisa simulasi) | Hanya informasi; status dideteksi otomatis (FR-16). Uji offline = mode pesawat | status_widgets.dart, posko_widgets.dart |
| Tombol sinkron ada di Antrean & Log | Tidak ada tombol kirim manual; Antrean hanya menampilkan **Coba Kirim Ulang Sekarang** saat ada data gagal (FR-17) | sync_log_screen.dart, queue_screen.dart |
| Akun dari HP lain tidak bisa login | Jika akun tidak ada di HP & online → login ke server, akun disimpan di HP, data ditarik | login_screen.dart, auth_repository.dart, api_service.dart |
| Daftar ulang nomor yang sudah ada di server diterima (sinkron gagal terus) | Saat online dicek ke server dulu → "Nomor sudah terdaftar. Silakan Masuk" | register_screen.dart, auth_repository.dart, api_service.dart |
| Data akun A terlihat & terkirim atas nama akun B di HP yang sama (NFR-11) | Satu HP = data satu akun; ganti akun → data lokal lama dibersihkan (peringatan bila belum terkirim) | local_data_owner.dart, login_screen.dart, *_repository.dart |
| Edit Laporan tidak merekam GPS kecuali tombol ditekan (FR-24) | GPS direkam otomatis saat halaman dibuka | edit_keterangan_screen.dart |
| Hapus laporan/kebutuhan yang bantuannya sudah diterima tanpa penjelasan | Dialog menjelaskan penerimaan & stok tidak ikut terhapus | detail_laporan_screen.dart, requirement_form_screen.dart |
| Hapus penerimaan yang barangnya sudah disalurkan → stok tidak masuk akal | Ditolak dengan penjelasan (NFR-06) | penerimaan_bantuan_screen.dart |
| Server mati saat HP online → data menunggu tanpa dicoba ulang | Dicoba ulang otomatis tiap 30 detik (FR-17) | app_state.dart |
| Notifikasi "Tertunda"/"Antrean" tertinggal setelah data terkirim | Dihapus otomatis setelah sinkron berhasil; notifikasi berulang tidak berbunyi ulang | notification_service.dart, app_state.dart |
| Alamat server diganti → notifikasi FCM tidak sampai | HP otomatis didaftarkan ulang ke server baru | push_service.dart |
| Log Sinkronisasi berisi log contoh palsu | Dihapus di HP (tetap ada untuk test) | sync_log_repository.dart |
| "Lupa password" menampilkan akun demo | Pesan biasa tanpa kredensial | login_screen.dart |

## Perapian tampilan (informasi tidak ditampilkan dua kali)
| Halaman | Sebelum | Sesudah |
| --- | --- | --- |
| Kartu kebutuhan (Beranda, Kebutuhan, Antrean) | Chip "Tinggi" + teks "Urgensi tinggi" | Satu chip **"Urgensi tinggi"** |
| Detail Kebutuhan | Nama, foto, koordinat, tanggal, keterangan masing-masing tampil 2x | Ringkasan (jumlah, urgensi, status, tanggal) + foto + lokasi + keterangan, masing-masing sekali |
| Detail Laporan | Tanggal diperbarui di banner & di tabel info | Sekali di tabel; tambah baris **Status Bantuan** |
| Profil | Koordinat di bawah nama & di bawah peta | Sekali, di bawah peta |
| Log Sinkronisasi | Jumlah data menunggu di banner & kartu statistik | Sekali, di kartu statistik |
| Rekap Stok | Persentase sisa stok belum ada (FR-27) | "Sisa X dari Y (Z%)" |

## Sinkronisasi saat aplikasi ditutup
| Kondisi | Yang terjadi |
| --- | --- |
| Aplikasi terbuka dan online | Data baru terkirim otomatis sekitar 2 detik setelah disimpan |
| Aplikasi terbuka dan offline | Data masuk Antrean dan terkirim otomatis begitu internet tersambung |
| Aplikasi **ditutup** dan masih ada antrean | Android WorkManager menunggu internet, lalu mengirim data tanpa perlu membuka aplikasi. Notifikasi berhasil dikirim server lewat FCM, notifikasi gagal berupa notifikasi lokal |
| Pengiriman gagal (server mati) | Dicoba ulang otomatis (30 detik saat aplikasi terbuka; jeda bertahap oleh Android saat aplikasi ditutup). Tombol **Coba Kirim Ulang Sekarang** muncul di Antrean (FR-17) |

Package tambahan: `workmanager` (pasang dengan `flutter pub add workmanager`).
Alamat server yang diganti di Log Sinkronisasi sekarang tersimpan, jadi tetap dipakai setelah aplikasi ditutup.

Catatan HP Xiaomi/POCO/Oppo/Vivo: agar tugas latar belakang tidak dimatikan sistem, buka Setelan → Aplikasi → PoskoSync → Penghemat baterai → pilih **Tidak ada batasan**, dan nyalakan **Mulai otomatis**.

## Perapian akhir (satuan, satu pintu, tanpa info ganda)
| Bagian | Sebelum | Sesudah |
| --- | --- | --- |
| Form Penyaluran | Satuan bisa dipilih bebas (bisa beda dengan stok) | Satuan otomatis dari stok barang; daftar barang menampilkan sisa stok; kolom Jumlah menampilkan satuan dan "Sisa stok" |
| Form Tambah Kebutuhan & Catat Bantuan Masuk | Satuan hanya dari daftar | Dropdown satuan + pilihan **Lainnya...** yang memunculkan kolom ketik tepat di bawahnya. Bila dari laporan, satuan terkunci sesuai laporan |
| Edit Laporan | Tulisan "Belum ada keterangan tambahan." masuk ke kolom & bisa tersimpan | Kolom kosong (hanya petunjuk abu-abu); tulisan itu hanya tampil di Detail |
| Kebutuhan terkirim | Dua halaman detail untuk data yang sama | Ketuk kartu: belum terkirim → Detail Kebutuhan, sudah terkirim → Detail Laporan. Tombol pensil di daftar Kebutuhan tetap ada untuk SEMUA data (edit penuh); jumlah tidak boleh kurang dari bantuan yang sudah diterima |
| Laporan | "8 laporan terkirim · Semua sudah tersinkron" (makna sama) | "8 laporan terkirim · 5 menunggu bantuan · 3 sudah diterima"; ikon status sesuai; nama pembuat cukup di Detail |
| Detail Laporan | Tanggal dibuat & diperbarui sama ditampilkan dua kali; tanpa foto | "Terakhir Diperbarui" hanya jika pernah diubah; foto kebutuhan tampil |
| Distribusi | "0 penyaluran tercatat" + "Belum ada penyaluran"; ikon Terima Bantuan dobel dengan kartu Beranda | Kartu "Rekap Stok Posko"; Catat Bantuan Masuk hanya dari Beranda |
| Penerimaan | "N penerimaan tercatat" mengulang daftar; pintu Rekap Stok kedua | Penjelas alur: stok dilihat di Distribusi → Rekap Stok |
| Beranda | "Lihat semua" = menu Kebutuhan | Dihapus |
| Notifikasi sinkron | "(0 kebutuhan, 0 penerimaan, 1 penyaluran)" | "1 penyaluran terkirim ke server." |
