import 'dart:io';

import 'package:flutter/material.dart';

import '../data/distribution_repository.dart';
import '../data/penerimaan_repository.dart';
import '../models/penyaluran.dart';
import '../routes/app_routes.dart';
import '../services/notification_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_bottom_nav.dart';
import '../widgets/posko_dialog.dart';
import '../widgets/posko_widgets.dart';
import 'form_penyaluran_screen.dart';
import 'rekap_stok_screen.dart';

class DaftarPenyaluranScreen extends StatefulWidget {
  const DaftarPenyaluranScreen({super.key});

  @override
  State<DaftarPenyaluranScreen> createState() => _DaftarPenyaluranScreenState();
}

class _DaftarPenyaluranScreenState extends State<DaftarPenyaluranScreen> {
  final _distRepo = DistributionRepository.instance;

  static const _bulan = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  String _formatTanggal(DateTime t) =>
      '${t.day} ${_bulan[t.month - 1]} ${t.year}';

  String _jam(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';

  String _labelTanggal(DateTime t) {
    final now = DateTime.now();
    final hariIni = DateTime(now.year, now.month, now.day);
    final tgl = DateTime(t.year, t.month, t.day);
    final selisih = hariIni.difference(tgl).inDays;
    if (selisih == 0) return 'Hari ini';
    if (selisih == 1) return 'Kemarin';
    return _formatTanggal(t);
  }

  void _snack(String teks, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(teks),
          backgroundColor: isError ? AppColors.danger : AppColors.accent,
        ),
      );
  }

  Future<void> _cekNotifStokKritis(String jenisBarang) async {
    final targetKey = jenisBarang.trim().toLowerCase();
    for (final s in _distRepo.stok) {
      if (s.nama.trim().toLowerCase() == targetKey && s.kritis) {
        await NotificationService.instance.showLowStockCriticalNotification(
          itemName: s.nama,
          remaining: s.sisa,
          totalReceived: s.awal,
          unit: s.satuan,
        );
        break;
      }
    }
  }

  Future<void> _tambah() async {
    final stok = _distRepo.stok;
    if (stok.isEmpty) {
      _snack(
        'Belum ada stok posko. Catat bantuan diterima melalui ikon Terima Bantuan di kanan atas.',
        isError: true,
      );
      return;
    }

    final hasil = await Navigator.push<Penyaluran>(
      context,
      MaterialPageRoute(builder: (_) => FormPenyaluranScreen(stok: stok)),
    );

    if (hasil == null || !mounted) return;
    _distRepo.add(hasil);
    await NotificationService.instance.showDistributionSavedNotification(
      recipientName: hasil.namaPenerima,
      itemName: hasil.jenisBarang,
      quantity: hasil.jumlah,
      unit: hasil.satuan,
    );
    await _cekNotifStokKritis(hasil.jenisBarang);
    if (!mounted) return;
    _snack('Penyaluran tercatat');
  }

  Future<void> _edit(Penyaluran lama) async {
    final stok = _distRepo.stok;
    final baru = await Navigator.push<Penyaluran>(
      context,
      MaterialPageRoute(
        builder: (_) => FormPenyaluranScreen(stok: stok, awal: lama),
      ),
    );

    if (baru == null || !mounted) return;
    _distRepo.update(lama, baru);
    await NotificationService.instance.showDistributionSavedNotification(
      recipientName: baru.namaPenerima,
      itemName: baru.jenisBarang,
      quantity: baru.jumlah,
      unit: baru.satuan,
    );
    await _cekNotifStokKritis(baru.jenisBarang);
    if (!mounted) return;
    _snack('Penyaluran berhasil diperbarui');
  }

  Future<void> _konfirmasiHapus(Penyaluran p) async {
    final confirmed = await showPoskoDialog(
      context,
      title: 'Hapus penyaluran ini?',
      message: 'Jumlah barang akan kembali ke stok posko.',
      confirmLabel: 'Ya, hapus',
      cancelLabel: 'Batal',
    );
    if (confirmed != true || !mounted) return;
    _distRepo.remove(p);
    _snack('Data dihapus');
  }

  void _bukaStok() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const RekapStokScreen()),
    );
  }

  Widget _thumbnail(Penyaluran p) {
    final ikon = Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(
        Icons.inventory_2_outlined,
        color: AppColors.primary,
        size: 26,
      ),
    );

    if (p.fotoPath == null) return ikon;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.file(
        File(p.fotoPath!),
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => ikon,
      ),
    );
  }

  Widget _kartu(Penyaluran p) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimens.cardRadius),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          onTap: () => _edit(p),
          borderRadius: BorderRadius.circular(AppDimens.cardRadius),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Row(
              children: [
                _thumbnail(p),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.namaPenerima, style: AppTextStyles.cardTitle),
                      const SizedBox(height: 2),
                      Text(
                        '${p.jenisBarang} · ${p.jumlah} ${p.satuan}',
                        style: AppTextStyles.cardQuantity,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.access_time_rounded,
                            size: 15,
                            color: AppColors.muted,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Tersalurkan · ${_jam(p.tanggal)}',
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                PoskoActionCircle(
                  icon: Icons.edit_outlined,
                  tooltip: 'Edit',
                  onTap: () => _edit(p),
                ),
                const SizedBox(width: 8),
                PoskoActionCircle(
                  icon: Icons.delete_outline,
                  tooltip: 'Hapus',
                  onTap: () => _konfirmasiHapus(p),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _bangunDaftar(List<Penyaluran> riwayat) {
    final widgets = <Widget>[];
    String? labelSebelumnya;
    for (final p in riwayat) {
      final label = _labelTanggal(p.tanggal);
      if (label != labelSebelumnya) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                Text(
                  _formatTanggal(p.tanggal),
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
        );
        labelSebelumnya = label;
      }
      widgets.add(_kartu(p));
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PoskoAppBar(
        title: 'Riwayat Penyaluran',
        actions: [
          IconButton(
            tooltip: 'Terima Bantuan',
            icon: const Icon(Icons.move_to_inbox_rounded,
                color: AppColors.primary, size: 25),
            onPressed: () => Navigator.pushNamed(context, AppRoutes.receiveAid),
          ),
          IconButton(
            tooltip: 'Rekap Stok Posko',
            icon: const Icon(Icons.bar_chart_rounded,
                color: AppColors.ink, size: 26),
            onPressed: _bukaStok,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([PenerimaanRepository.instance, _distRepo]),
        builder: (context, _) {
          final riwayat = _distRepo.riwayat;
          final jumlahWarga = riwayat.map((p) => p.namaPenerima).toSet().length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(
              AppDimens.screenPadding,
              10,
              AppDimens.screenPadding,
              92,
            ),
            children: [
              PoskoBanner(
                icon: Icons.inventory_2_outlined,
                title: '${riwayat.length} penyaluran tercatat',
                subtitle:
                    'Bantuan untuk $jumlahWarga warga · ketuk untuk lihat Rekap Stok',
                onTap: _bukaStok,
              ),
              if (riwayat.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: PoskoBanner(
                    icon: Icons.check_circle_outline_rounded,
                    title: 'Belum ada penyaluran',
                    subtitle: 'Ketuk tombol + Tambah untuk mencatat penyaluran',
                    tinted: true,
                  ),
                )
              else
                ..._bangunDaftar(riwayat),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _tambah,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        icon: const Icon(Icons.add, size: 22),
        label: const Text(
          'Tambah',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      bottomNavigationBar: const PoskoBottomNav(currentIndex: 3),
    );
  }
}
