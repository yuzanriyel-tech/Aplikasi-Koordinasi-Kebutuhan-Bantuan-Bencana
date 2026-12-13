import 'dart:async';

import 'package:flutter/material.dart';

import '../data/item_repository.dart';
import '../data/penerimaan_repository.dart';
import '../models/item.dart';
import '../models/laporan_bantuan.dart';
import '../routes/app_routes.dart';
import '../services/notification_service.dart';
import 'detail_laporan_screen.dart';
import 'riwayat_laporan_screen.dart';

class RiwayatLaporanPage extends StatelessWidget {
  const RiwayatLaporanPage({super.key});

  static void perbarui(LaporanBantuan laporan) {
    final existing = ItemRepository.instance.byId(laporan.id);
    if (existing == null) return;
    ItemRepository.instance.update(
      existing.copyWith(
        note: laporan.keterangan,
        latitude: laporan.latitude ?? existing.latitude,
        longitude: laporan.longitude ?? existing.longitude,
        updatedAt: laporan.terakhirDiperbarui,
      ),
    );
    unawaited(
      NotificationService.instance.showReportOrReceiveNotification(
        title: 'Laporan Diperbarui',
        body:
            'Perubahan ${laporan.namaKebutuhan} disimpan di perangkat dan akan dikirim ke server saat online.',
      ),
    );
  }

  static void hapus(String id) {
    final existing = ItemRepository.instance.byId(id);
    ItemRepository.instance.remove(id);
    unawaited(
      NotificationService.instance.showReportOrReceiveNotification(
        title: 'Laporan Dihapus',
        body: existing != null
            ? 'Laporan ${existing.title} telah dihapus dari riwayat.'
            : 'Laporan telah dihapus dari riwayat.',
      ),
    );
  }

  static Future<void> bukaDetail(BuildContext context, Item item) async {
    if (item.syncStatus != SyncStatus.sent) {
      await Navigator.pushNamed(context, AppRoutes.detail, arguments: item);
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailLaporanScreen(
          laporan: LaporanBantuan.fromItem(item),
          onUpdate: perbarui,
          onDelete: hapus,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        ItemRepository.instance,
        PenerimaanRepository.instance,
      ]),
      builder: (context, _) {
        final laporan = ItemRepository.instance.sentItems
            .map(LaporanBantuan.fromItem)
            .toList(growable: false);
        return RiwayatLaporanScreen(
          laporan: laporan,
          onUpdate: perbarui,
          onDelete: hapus,
        );
      },
    );
  }
}
