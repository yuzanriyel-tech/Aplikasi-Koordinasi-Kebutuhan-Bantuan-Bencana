import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:first_project/main.dart';
import 'package:first_project/models/item.dart';
import 'package:first_project/routes/app_routes.dart';
import 'package:first_project/screens/detail_screen.dart';
import 'package:first_project/screens/not_found_screen.dart';
import 'package:first_project/screens/requirement_form_screen.dart';

void main() {
  group('Halaman Tambahan (Splash, Detail, Edit & Unknown Route)', () {
    testWidgets(
        'LandingScreen tampil dan otomatis pindah ke Login setelah 1.5 detik',
        (tester) async {
      await tester.pumpWidget(
        const PoskoSyncApp(initialRoute: AppRoutes.landing),
      );

      expect(find.text('PoskoSync'), findsOneWidget);
      expect(
        find.text(
            'Koordinasi kebutuhan bantuan\nbencana, online maupun offline'),
        findsOneWidget,
      );

      // Majukan timer 1.5 detik agar otomatis pindah ke halaman Login
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
    });

    testWidgets(
        'DetailScreen menampilkan detail barang, GPS, keterangan, dan tombol Edit jika belum terkirim (FR-13)',
        (tester) async {
      final pendingItem = Item(
        id: 'detail-test-1',
        clientId: 'client-detail-1',
        title: 'Selimut Tebal',
        quantity: 25,
        unit: 'lembar',
        urgency: Urgency.tinggi,
        note: 'Untuk pengungsi lansia dan balita di posko utama',
        latitude: -0.9471,
        longitude: 100.4172,
        createdAt: DateTime(2026, 12, 12, 10, 30),
        syncStatus: SyncStatus.pending,
      );

      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: AppRoutes.onGenerateRoute,
          home: DetailScreen(item: pendingItem),
        ),
      );
      await tester.pumpAndSettle();

      // Verifikasi data item tampil tanpa pengulangan
      expect(find.text('Selimut Tebal'), findsOneWidget);
      expect(find.text('Koordinat GPS Posko'), findsOneWidget);
      expect(find.text('-0.9471, 100.4172'), findsOneWidget);
      expect(find.text('Keterangan'), findsOneWidget);
      expect(
        find.text('Untuk pengungsi lansia dan balita di posko utama'),
        findsOneWidget,
      );

      // Item belum terkirim -> tombol Edit Kebutuhan harus muncul dan membuka Form Edit
      final editBtn = find.byTooltip('Edit Kebutuhan');
      expect(editBtn, findsOneWidget);

      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      expect(find.byType(RequirementFormScreen), findsOneWidget);
    });

    testWidgets(
        'DetailScreen menyembunyikan tombol Edit Kebutuhan jika status sudah Terkirim (FR-13)',
        (tester) async {
      final sentItem = Item(
        id: 'detail-test-2',
        clientId: 'client-detail-2',
        title: 'Beras Medium',
        quantity: 50,
        unit: 'kg',
        urgency: Urgency.sedang,
        note: 'Sudah diverifikasi posko',
        latitude: -0.9471,
        longitude: 100.4172,
        createdAt: DateTime(2026, 12, 12, 11, 00),
        syncStatus: SyncStatus.sent,
      );

      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: AppRoutes.onGenerateRoute,
          home: DetailScreen(item: sentItem),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Edit Kebutuhan'), findsNothing);
    });

    testWidgets('Rute tidak dikenal menampilkan NotFoundScreen',
        (tester) async {
      await tester.pumpWidget(
        const PoskoSyncApp(initialRoute: '/halaman-ngawur-404'),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NotFoundScreen), findsOneWidget);
    });
  });
}
