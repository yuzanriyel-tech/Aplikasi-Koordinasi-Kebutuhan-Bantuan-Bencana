import 'dart:async';

import 'package:flutter/material.dart';

import '../data/item_repository.dart';
import '../data/penerimaan_repository.dart';
import '../models/laporan_bantuan.dart';
import '../services/notification_service.dart';
import 'riwayat_laporan_screen.dart';

/// Halaman Riwayat Laporan (Modul D — FR-21 s.d. FR-26) yang tersambung langsung
/// ke satu sumber data SQLite ([ItemRepository] berstatus `sent` & [PenerimaanRepository]).
class RiwayatLaporanPage extends StatelessWidget {
  const RiwayatLaporanPage({super.key});

  void _perbarui(LaporanBantuan laporan) {
    final existing = ItemRepository.instance.byId(laporan.id);
    if (existing == null) return;
    ItemRepository.instance.update(
      existing.copyWith(
        note: laporan.keterangan,
        latitude: laporan.latitude ?? existing.latitude,
        longitude: laporan.longitude ?? existing.longitude,
        updatedAt: laporan.terakhirDiperbarui,
      ),
      preserveSyncStatus: true,
    );
    unawaited(
      NotificationService.instance.showReportOrReceiveNotification(
        title: 'Laporan Diperbarui',
        body: 'Keterangan dan koordinat GPS untuk ${laporan.namaKebutuhan} berhasil disimpan.',
      ),
    );
  }

  void _hapus(String id) {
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
          onUpdate: _perbarui,
          onDelete: _hapus,
        );
      },
    );
  }
}
