import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:first_project/main.dart';
import 'package:first_project/models/item.dart';
import 'package:first_project/routes/app_routes.dart';
import 'package:first_project/screens/detail_screen.dart';
import 'package:first_project/screens/not_found_screen.dart';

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
        'DetailScreen menampilkan detail barang, GPS, keterangan, dan bisa menambah catatan',
        (tester) async {
      final sampleItem = Item(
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
          home: DetailScreen(item: sampleItem),
        ),
      );
      await tester.pumpAndSettle();

      // Verifikasi data item tampil di layar
      expect(find.text('Selimut Tebal'), findsWidgets);
      expect(find.text('Koordinat GPS Posko'), findsOneWidget);
      expect(find.textContaining('-0.9471, 100.4172'), findsWidgets);
      expect(find.text('Keterangan'), findsOneWidget);
      expect(
        find.text('Untuk pengungsi lansia dan balita di posko utama'),
        findsOneWidget,
      );

      // Lompat langsung ke paling bawah ListView tempat tombol 'Tulis Catatan' berada
      final scrollableState = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      scrollableState.position.jumpTo(
        scrollableState.position.maxScrollExtent,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tulis Catatan'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).first,
        'Sudah dicek kondisi layak pakai',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();

      expect(
        find.text('Catatan: Sudah dicek kondisi layak pakai'),
        findsOneWidget,
      );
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
