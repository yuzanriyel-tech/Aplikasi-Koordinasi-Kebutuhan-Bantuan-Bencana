import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:first_project/data/auth_repository.dart';
import 'package:first_project/data/distribution_repository.dart';
import 'package:first_project/data/item_repository.dart';
import 'package:first_project/data/penerimaan_repository.dart';
import 'package:first_project/data/sync_log_repository.dart';
import 'package:first_project/data/sync_meta_repository.dart';
import 'package:first_project/main.dart';
import 'package:first_project/models/item.dart';
import 'package:first_project/models/penerimaan.dart';
import 'package:first_project/models/penyaluran.dart';
import 'package:first_project/models/stok_barang.dart';
import 'package:first_project/routes/app_routes.dart';
import 'package:first_project/screens/form_penyaluran_screen.dart';
import 'package:first_project/services/api_service.dart';
import 'package:first_project/state/app_state.dart';
import 'package:first_project/utils/validators.dart';
import 'package:first_project/widgets/auth_widgets.dart';

void main() {
  group('Validators', () {
    test('phone menerima nomor Indonesia dan menolak yang salah', () {
      expect(Validators.phone('081234567890'), isNull);
      expect(Validators.phone('+6281234567890'), isNull);
      expect(Validators.phone(''), isNotNull);
      expect(Validators.phone('12345'), isNotNull);
    });

    test('quantity harus angka lebih dari 0', () {
      expect(Validators.quantity('10'), isNull);
      expect(Validators.quantity('0'), isNotNull);
      expect(Validators.quantity('abc'), isNotNull);
      expect(Validators.quantity(''), isNotNull);
    });

    test('confirmPassword harus sama dengan password', () {
      expect(Validators.confirmPassword('password123', 'password123'), isNull);
      expect(Validators.confirmPassword('beda', 'password123'), isNotNull);
    });
  });

  group('Login & Profil Posko (Modul Dasar)', () {
    testWidgets('menampilkan pesan wajib diisi dan tanpa tombol kembali',
        (tester) async {
      await tester
          .pumpWidget(const PoskoSyncApp(initialRoute: AppRoutes.login));

      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(find.text('Nomor telepon'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);

      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pump();

      expect(find.text('Nomor telepon wajib diisi'), findsOneWidget);
      expect(find.text('Password wajib diisi'), findsOneWidget);
    });

    testWidgets(
        'menampilkan pesan inline saat kredensial salah dan validasi baru muncul setelah klik Masuk',
        (tester) async {
      await tester
          .pumpWidget(const PoskoSyncApp(initialRoute: AppRoutes.login));

      // Mengetik ke salah satu field tidak boleh memicu pesan merah di field lain sebelum klik Masuk
      await tester.enterText(find.byType(TextFormField).at(0), '081234567890');
      await tester.pump();
      expect(find.text('Password wajib diisi'), findsNothing);

      await tester.enterText(find.byType(TextFormField).at(1), 'salahsalah');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pumpAndSettle();

      expect(find.text('Nomor telepon atau password salah'), findsOneWidget);
      expect(find.text('Error'), findsNothing);
      expect(find.text('OK'), findsNothing);
    });

    testWidgets('masuk ke beranda dengan akun demo', (tester) async {
      await tester
          .pumpWidget(const PoskoSyncApp(initialRoute: AppRoutes.login));

      await tester.enterText(find.byType(TextFormField).at(0), '081234567890');
      await tester.enterText(find.byType(TextFormField).at(1), 'password123');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pumpAndSettle();

      expect(find.text('Beranda'), findsWidgets);
      expect(find.text('Antrean'), findsOneWidget);
    });

    testWidgets(
        'kotak input nomor telepon dan password tetap terlihat di atas keyboard saat keyboard muncul',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const PoskoSyncApp(initialRoute: AppRoutes.login));
      await tester.pumpAndSettle();

      final keyboardTop = 844.0 - 320.0;
      final phoneRect = tester.getRect(find.byType(TextFormField).at(0));
      final passRect = tester.getRect(find.byType(TextFormField).at(1));
      final loginBgRect = tester.getRect(find.byType(AuthBackground));

      expect(loginBgRect.size, const Size(390, 844));
      expect(phoneRect.top, greaterThanOrEqualTo(0));
      expect(phoneRect.bottom, lessThanOrEqualTo(keyboardTop));
      expect(passRect.bottom, lessThanOrEqualTo(keyboardTop));

      // Pastikan latar Daftar Posko tetap penuh dan kartu formulir naik ke atas saat keyboard terbuka
      await tester.pumpWidget(const SizedBox.shrink()); // lepas app pertama
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpWidget(
        const PoskoSyncApp(
          key: ValueKey('register-kb'),
          initialRoute: AppRoutes.register,
        ),
      );
      await tester.pumpAndSettle();
      final regTopBefore =
          tester.getRect(find.byType(TextFormField).at(0)).top;

      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await tester.pumpAndSettle();
      final regBgRect = tester.getRect(find.byType(AuthBackground));
      final regTopAfter =
          tester.getRect(find.byType(TextFormField).at(0)).top;
      final regPhoneRect = tester.getRect(find.byType(TextFormField).at(1));
      expect(regBgRect.size, const Size(390, 844));
      expect(regTopAfter, lessThan(regTopBefore));
      expect(regPhoneRect.bottom, lessThanOrEqualTo(keyboardTop));
    });

    testWidgets(
        'layar Profil Posko menampilkan data dan bisa diperbarui (FR-03)',
        (tester) async {
      AuthRepository.instance.login('081234567890', 'password123');
      await tester.pumpWidget(
        const PoskoSyncApp(initialRoute: AppRoutes.profile),
      );
      await tester.pumpAndSettle();

      expect(find.text('Profil Posko'), findsOneWidget);
      expect(find.text('Simpan Perubahan'), findsOneWidget);
      expect(find.text('Ubah lokasi'), findsOneWidget);
    });

    testWidgets(
        'Daftar Posko menampilkan pesan inline saat nomor sudah terdaftar tanpa dialog popup',
        (tester) async {
      await tester.pumpWidget(
        const PoskoSyncApp(initialRoute: AppRoutes.register),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Zira Petugas');
      await tester.enterText(find.byType(TextFormField).at(1), '081234567890');
      await tester.enterText(find.byType(TextFormField).at(2), 'Posko Utama');
      await tester.enterText(find.byType(TextFormField).at(3), 'password123');
      await tester.enterText(find.byType(TextFormField).at(4), 'password123');

      final daftarBtn = find.widgetWithText(FilledButton, 'Daftar');
      await tester.ensureVisible(daftarBtn);
      await tester.pump();
      await tester.tap(daftarBtn);
      await tester.pumpAndSettle();

      expect(find.text('Nomor telepon sudah terdaftar'), findsOneWidget);
      expect(find.text('Error'), findsNothing);
    });
  });

  group('Daftar kebutuhan (Modul A & B)', () {
    testWidgets('menampilkan kartu dan indikator status tanpa tombol kembali',
        (tester) async {
      await tester.pumpWidget(
        const PoskoSyncApp(initialRoute: AppRoutes.requirements),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(find.text('Daftar kebutuhan'), findsOneWidget);
      expect(find.text('Beras'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      // Urgensi tampil sebagai satu chip "Urgensi tinggi" (tanpa teks ganda).
      expect(find.text('Tinggi'), findsNothing);
      expect(find.text('Urgensi tinggi'), findsWidgets);
    });

    testWidgets(
        'layar Antrean Sinkronisasi tampil tanpa tombol kembali dengan filter dan tombol Perbarui GPS',
        (tester) async {
      await tester.pumpWidget(
        const PoskoSyncApp(initialRoute: AppRoutes.queue),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(find.text('Antrean Sinkronisasi'), findsOneWidget);
      expect(find.text('Semua'), findsOneWidget);
      expect(find.text('Urgensi tinggi'), findsWidgets);
      expect(find.text('Gagal'), findsOneWidget);
      expect(find.text('Perbarui GPS'), findsWidgets);
    });

    testWidgets('form tambah menolak isian kosong dan foto wajib diambil',
        (tester) async {
      await tester.pumpWidget(
        const PoskoSyncApp(initialRoute: AppRoutes.requirementInput),
      );

      expect(find.text('Pilih satuan'), findsOneWidget);
      expect(find.text('Ambil Foto'), findsOneWidget);

      await tester.ensureVisible(find.text('Simpan di Perangkat'));
      await tester.pump();
      await tester.tap(find.text('Simpan di Perangkat'));
      await tester.pump();

      expect(find.text('Jenis barang wajib diisi'), findsOneWidget);
      expect(find.text('Jumlah wajib diisi'), findsOneWidget);
      expect(find.text('Pilih satuan'), findsNWidgets(2));
      expect(find.text('Pilih tingkat urgensi'), findsOneWidget);
      expect(find.text('Foto kondisi lapangan wajib diambil'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
    });
  });

  group('Alur PRD v2.0: Sinkronisasi, Terima Bantuan, Stok & Distribusi', () {
    testWidgets('Keluar Akun di halaman Profil kembali ke halaman Masuk',
        (tester) async {
      // Satu pintu: tombol Keluar hanya ada di Profil (tidak lagi di Beranda).
      await tester.pumpWidget(const PoskoSyncApp(initialRoute: AppRoutes.home));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Keluar'), findsNothing);

      await tester.tap(find.byTooltip('Profil Posko'));
      await tester.pumpAndSettle();
      final keluarBtn = find.text('Keluar Akun');
      await tester.ensureVisible(keluarBtn);
      await tester.pump();
      await tester.tap(keluarBtn);
      await tester.pumpAndSettle();

      expect(find.text('Keluar dari akun?'), findsOneWidget);
      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
    });

    test(
        'alur PRD v2.0: kebutuhan terkirim masuk Laporan, stok hanya bertambah saat Terima Bantuan dan berkurang saat Penyaluran',
        () {
      final itemRepo = ItemRepository.instance;
      final recvRepo = PenerimaanRepository.instance;
      final distRepo = DistributionRepository.instance;

      const uniqueTitle = 'Tenda Darurat PRD';
      final newItem = Item(
        id: 'test-prd-need',
        clientId: 'need-prd-test',
        title: uniqueTitle,
        quantity: 12,
        unit: 'unit',
        urgency: Urgency.tinggi,
        createdAt: DateTime.now(),
        syncStatus: SyncStatus.pending,
      );

      itemRepo.add(newItem);
      expect(
        itemRepo.sentItems.any((e) => e.id == newItem.id),
        isFalse,
      );

      // Sinkronisasi memindahkan ke Riwayat Laporan, tetapi belum menambah stok
      itemRepo.markAllSynced();
      expect(
        itemRepo.sentItems.any((e) => e.id == newItem.id),
        isTrue,
      );
      expect(
        distRepo.stok.any((s) => s.nama == uniqueTitle),
        isFalse,
      );

      // Terima bantuan (FR-25) menambah Rekap Stok Posko (FR-27)
      final penerimaan = PenerimaanBantuan(
        id: 'test-prd-recv',
        kebutuhanClientId: newItem.clientId,
        jenisBarang: uniqueTitle,
        jumlahDiterima: 10,
        satuan: 'unit',
        receivedAt: DateTime.now(),
      );
      recvRepo.add(penerimaan);

      final stokSetelahTerima =
          distRepo.stok.firstWhere((s) => s.nama == uniqueTitle);
      expect(stokSetelahTerima.awal, 10);
      expect(stokSetelahTerima.sisa, 10);

      // Penyaluran (FR-28) mengurangi sisa stok
      final penyaluran = Penyaluran(
        id: 'test-prd-dist',
        namaPenerima: 'Budi Santoso',
        jenisBarang: uniqueTitle,
        jumlah: 4,
        satuan: 'unit',
        tanggal: DateTime.now(),
      );
      distRepo.add(penyaluran);

      final stokSetelahSalur =
          distRepo.stok.firstWhere((s) => s.nama == uniqueTitle);
      expect(stokSetelahSalur.awal, 10);
      expect(stokSetelahSalur.tersalur, 4);
      expect(stokSetelahSalur.sisa, 6);

      // Bersihkan data uji
      distRepo.remove(penyaluran);
      recvRepo.remove(penerimaan.id);
      itemRepo.remove(newItem.id);
    });

    test('StokBarang.kritis aktif saat sisa <= 20% atau sisa <= 5', () {
      expect(
        StokBarang(nama: 'Air Mineral', satuan: 'dus', awal: 50, tersalur: 42)
            .kritis,
        isTrue,
      );
      expect(
        StokBarang(nama: 'Beras', satuan: 'kg', awal: 100, tersalur: 95).kritis,
        isTrue,
      );
      expect(
        StokBarang(nama: 'Air Mineral', satuan: 'dus', awal: 50, tersalur: 20)
            .kritis,
        isFalse,
      );
    });

    test('sinkronisasi HTTP REST API mengubah status Terkirim & mencatat SyncLog',
        () async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          return http.Response(
            jsonEncode({'ok': true, 'token': 'mock-bearer-token'}),
            200,
          );
        }
        if (request.url.path == '/api/sync' && request.method == 'POST') {
          expect(
            request.headers['Authorization'],
            'Bearer mock-bearer-token',
          );
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final keb = (body['kebutuhan'] as List).length;
          final rec = (body['penerimaan'] as List).length;
          final dis = (body['penyaluran'] as List).length;
          return http.Response(
            jsonEncode({
              'ok': true,
              'summary': {
                'kebutuhan': keb,
                'penerimaan': rec,
                'penyaluran': dis,
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync' && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'ok': true,
              'server_time': 1,
              'data': {'kebutuhan': [], 'penerimaan': [], 'penyaluran': []},
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      ApiService.instance.setClientForTest(mockClient);
      addTearDown(ApiService.instance.resetClientForTest);

      final itemRepo = ItemRepository.instance;
      itemRepo.markAllSynced();
      AppState.instance.setOnline(true);

      final testItem = Item(
        id: 'api-sync-test-1',
        clientId: 'need-api-sync-1',
        title: 'Obat P3K',
        quantity: 5,
        unit: 'kotak',
        urgency: Urgency.tinggi,
        createdAt: DateTime.now(),
        syncStatus: SyncStatus.pending,
      );
      itemRepo.add(testItem);

      final ok = await AppState.instance.syncNow();
      expect(ok, isTrue);
      expect(itemRepo.byId(testItem.id)?.syncStatus, SyncStatus.sent);
      expect(SyncLogRepository.instance.logs.first.isSuccess, isTrue);

      itemRepo.remove(testItem.id);
      AppState.instance.setOnline(false);
    });

    test('pull sync menggabungkan perubahan server & mengirim tombstone hapus',
        () async {
      Map<String, dynamic>? pushed;
      var pullSince = '';
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          return http.Response(
            jsonEncode({'ok': true, 'token': 'mock-bearer-token'}),
            200,
          );
        }
        if (request.url.path == '/api/sync' && request.method == 'POST') {
          pushed = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'ok': true,
              'summary': {'kebutuhan': 0, 'penerimaan': 0, 'penyaluran': 0},
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync' && request.method == 'GET') {
          pullSince = request.url.queryParameters['since'] ?? '';
          return http.Response(
            jsonEncode({
              'ok': true,
              'server_time': 9000000000000,
              'data': {
                'kebutuhan': [
                  {
                    'client_id': 'need-remote-1',
                    'id': 'remote-1',
                    'title': 'Tenda Pleton',
                    'quantity': 3,
                    'unit': 'unit',
                    'urgency': 'tinggi',
                    'note': '',
                    'has_photo': 1,
                    'photo_path': '/data/hp-lain/foto.jpg',
                    'photo_url': '/uploads/remote.jpg',
                    'latitude': -0.9,
                    'longitude': 100.4,
                    'created_at': 1000,
                    'updated_at': 2000,
                    'deleted_at': null,
                    'posko_name': 'Posko Demo',
                  },
                ],
                'penerimaan': [],
                'penyaluran': [],
              },
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      ApiService.instance.setClientForTest(mockClient);
      addTearDown(ApiService.instance.resetClientForTest);

      final itemRepo = ItemRepository.instance;
      itemRepo.markAllSynced();
      AppState.instance.setOnline(true);

      // Hapus lokal → tombstone harus ikut terkirim di POST /api/sync.
      final doomed = Item(
        id: 'doomed-1',
        clientId: 'need-doomed-1',
        title: 'Terpal',
        quantity: 1,
        unit: 'lembar',
        urgency: Urgency.sedang,
        createdAt: DateTime.now(),
        syncStatus: SyncStatus.sent,
      );
      itemRepo.add(doomed);
      itemRepo.remove(doomed.id);
      expect(
        SyncMetaRepository.instance
            .hasTombstone(SyncMetaRepository.entityKebutuhan, 'need-doomed-1'),
        isTrue,
      );

      final ok = await AppState.instance.syncNow();
      expect(ok, isTrue);

      final deleted = (pushed!['deleted'] as Map<String, dynamic>)['kebutuhan']
          as List<dynamic>;
      expect(
        deleted.any((e) => (e as Map)['client_id'] == 'need-doomed-1'),
        isTrue,
      );
      expect(
        SyncMetaRepository.instance
            .hasTombstone(SyncMetaRepository.entityKebutuhan, 'need-doomed-1'),
        isFalse,
      );

      // Data server masuk ke repositori lokal dengan URL foto server,
      // tanpa memakai path foto milik HP lain.
      final pulled = itemRepo.items
          .where((e) => e.clientId == 'need-remote-1')
          .toList();
      expect(pulled, hasLength(1));
      expect(pulled.first.syncStatus, SyncStatus.sent);
      expect(pulled.first.photoUrl, '/uploads/remote.jpg');
      expect(pulled.first.photoPath, isNull);
      expect(pullSince, isNotEmpty);

      // Soft delete dari server menghapus data lokal.
      itemRepo.mergeRemote([
        {
          'client_id': 'need-remote-1',
          'id': 'remote-1',
          'title': 'Tenda Pleton',
          'quantity': 3,
          'unit': 'unit',
          'urgency': 'tinggi',
          'created_at': 1000,
          'updated_at': 3000,
          'deleted_at': 3000,
        },
      ]);
      expect(
        itemRepo.items.any((e) => e.clientId == 'need-remote-1'),
        isFalse,
      );

      AppState.instance.setOnline(false);
    });

    testWidgets('layar Log Sinkronisasi (Modul C — FR-18) tampil normal',
        (tester) async {
      await tester.pumpWidget(
        const PoskoSyncApp(initialRoute: AppRoutes.syncLogs),
      );
      await tester.pumpAndSettle();

      expect(find.text('Log Sinkronisasi'), findsOneWidget);
      expect(find.text('Menunggu'), findsOneWidget);
      expect(find.text('Terkirim'), findsOneWidget);
      expect(find.text('Gagal'), findsOneWidget);
      expect(find.text('Riwayat aktivitas sinkronisasi'), findsOneWidget);
    });

    testWidgets(
        'layar Riwayat Laporan (Modul D) membaca data terkirim tanpa tombol kembali atau Terima Bantuan',
        (tester) async {
      await tester.pumpWidget(
        const PoskoSyncApp(initialRoute: AppRoutes.history),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(find.text('Laporan'), findsWidgets);
      expect(find.text('Terima Bantuan'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Beras'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Beras'), findsOneWidget);
    });

    testWidgets(
        'Terima Bantuan: satu pintu lewat kartu Beranda (tidak ada ikon ganda di Distribusi)',
        (tester) async {
      await tester.pumpWidget(
        const PoskoSyncApp(key: ValueKey('home'), initialRoute: AppRoutes.home),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Terima Bantuan'), findsNothing);
      await tester.tap(find.text('Catat Bantuan Masuk'));
      await tester.pumpAndSettle();
      expect(find.text('Penerimaan Bantuan'), findsOneWidget);
      expect(find.text('Terima Bantuan'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Riwayat bantuan diterima'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Riwayat bantuan diterima'), findsOneWidget);

      // Lepas aplikasi pertama sepenuhnya: navigatorKey bersifat global
      // (dipakai FCM), jadi tanpa ini tumpukan halaman lama ikut terbawa.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        const PoskoSyncApp(
          key: ValueKey('dist'),
          initialRoute: AppRoutes.distribution,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Terima Bantuan'), findsNothing);
      expect(find.text('Rekap Stok Posko'), findsOneWidget);
    });

    test(
        'rekap stok memisahkan barang sama dengan satuan berbeda (mis. Air Mineral botol vs dus)',
        () {
      final recvRepo = PenerimaanRepository.instance;
      final distRepo = DistributionRepository.instance;

      const namaBarang = 'Air Mineral Uji Multi Satuan';
      final recvBotol = PenerimaanBantuan(
        id: 'recv-multi-botol',
        clientId: 'recv-multi-botol-cid',
        jenisBarang: namaBarang,
        jumlahDiterima: 88,
        satuan: 'botol',
        receivedAt: DateTime.now(),
      );
      final recvDus = PenerimaanBantuan(
        id: 'recv-multi-dus',
        clientId: 'recv-multi-dus-cid',
        jenisBarang: namaBarang,
        jumlahDiterima: 100,
        satuan: 'dus',
        receivedAt: DateTime.now(),
      );
      final distBotol = Penyaluran(
        id: 'dist-multi-botol',
        clientId: 'dist-multi-botol-cid',
        namaPenerima: 'Warga Uji',
        jenisBarang: namaBarang,
        jumlah: 10,
        satuan: 'botol',
        tanggal: DateTime.now(),
      );

      recvRepo.add(recvBotol);
      recvRepo.add(recvDus);
      distRepo.add(distBotol);

      addTearDown(() {
        distRepo.remove(distBotol);
        recvRepo.remove(recvBotol.id);
        recvRepo.remove(recvDus.id);
      });

      final stokItems = distRepo.stok
          .where((s) => s.nama == namaBarang)
          .toList(growable: false);
      expect(stokItems, hasLength(2));

      final stokBotol = stokItems.firstWhere((s) => s.satuan == 'botol');
      final stokDus = stokItems.firstWhere((s) => s.satuan == 'dus');
      expect(stokBotol.awal, 88);
      expect(stokBotol.tersalur, 10);
      expect(stokBotol.sisa, 78);
      expect(stokDus.awal, 100);
      expect(stokDus.tersalur, 0);
      expect(stokDus.sisa, 100);
    });

    testWidgets(
        'form distribusi validasi jumlah, foto wajib, dropdown awal kosong, tanpa card peringatan',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home:
              FormPenyaluranScreen(stok: DistributionRepository.instance.stok),
        ),
      );

      expect(find.text('Jenis Barang'), findsOneWidget);
      expect(find.text('Satuan'), findsOneWidget);
      expect(find.text('Pilih jenis barang'), findsOneWidget);
      expect(find.text('Pilih satuan'), findsOneWidget);
      expect(find.textContaining('Sisa stok:'), findsNothing);
      expect(find.byIcon(Icons.scale_outlined), findsNothing);
      expect(find.byIcon(Icons.inventory_2_outlined), findsNothing);

      // Mengetik nama penerima tidak boleh langsung memicu validasi merah di field lain
      await tester.enterText(find.byType(TextFormField).at(0), 'Siti Aminah');
      await tester.pump();
      expect(find.text('Jumlah harus berupa angka lebih dari 0'), findsNothing);
      expect(find.text('Foto bukti serah terima wajib diambil'), findsNothing);

      // Klik Simpan saat kosong -> semua pesan validasi muncul
      await tester.ensureVisible(find.text('Simpan Penyaluran'));
      await tester.pump();
      await tester.tap(find.text('Simpan Penyaluran'));
      await tester.pump();
      expect(find.text('Pilih jenis barang'), findsNWidgets(2));
      expect(find.text('Pilih satuan'), findsNWidgets(2));
      expect(
          find.text('Jumlah harus berupa angka lebih dari 0'), findsOneWidget);
      expect(
          find.text('Foto bukti serah terima wajib diambil'), findsOneWidget);
      expect(find.text('Melebihi sisa stok'), findsNothing);

      // Pilih Beras + satuan kg dari dropdown lalu isi jumlah melebihi stok
      final jenisDropdown = find.byType(DropdownButtonFormField<String>).at(0);
      await tester.ensureVisible(jenisDropdown);
      await tester.pump();
      await tester.tap(jenisDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Beras').last);
      await tester.pumpAndSettle();

      final satuanDropdown = find.byType(DropdownButtonFormField<String>).at(1);
      await tester.ensureVisible(satuanDropdown);
      await tester.pump();
      await tester.tap(satuanDropdown);
      await tester.pumpAndSettle();
      // Khusus Beras, satuan hanya mengikuti stok Beras (kg), bukan satuan barang lain.
      expect(find.text('helai'), findsNothing);
      expect(find.text('dus'), findsNothing);
      await tester.tap(find.text('kg').last);
      await tester.pumpAndSettle();

      final jumlahField = find.ancestor(
        of: find.text('Contoh: 5'),
        matching: find.byType(TextFormField),
      );
      await tester.ensureVisible(jumlahField);
      await tester.pump();
      await tester.enterText(jumlahField, '9999');
      await tester.pump();
      expect(find.text('Melebihi sisa stok'), findsOneWidget);
      expect(find.text('Jumlah harus berupa angka lebih dari 0'), findsNothing);
      expect(find.text('Peringatan kritis'), findsNothing);
    });

    testWidgets('peta OpenStreetMap tampil dengan kontrol zoom dan Lokasi saya',
        (tester) async {
      await tester.pumpWidget(const PoskoSyncApp(initialRoute: AppRoutes.map));
      await tester.pumpAndSettle();

      expect(find.text('Lokasi Posko'), findsOneWidget);
      expect(find.text('Lokasi saya'), findsOneWidget);
      expect(find.byTooltip('Perbesar peta'), findsOneWidget);
      expect(find.byTooltip('Perkecil peta'), findsOneWidget);
      expect(find.text('Simpan Lokasi'), findsOneWidget);
    });
  });
}
