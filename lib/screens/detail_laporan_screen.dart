import 'package:flutter/material.dart';

import '../data/item_repository.dart';
import '../data/penerimaan_repository.dart';
import '../models/item.dart';
import '../models/laporan_bantuan.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_photo.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_dialog.dart';
import '../widgets/posko_osm_map.dart';
import '../widgets/posko_widgets.dart';
import 'edit_keterangan_screen.dart';

class DetailLaporanScreen extends StatefulWidget {
  final LaporanBantuan laporan;
  final ValueChanged<LaporanBantuan> onUpdate;
  final ValueChanged<String> onDelete;

  const DetailLaporanScreen({
    super.key,
    required this.laporan,
    required this.onUpdate,
    required this.onDelete,
  });

  @override
  State<DetailLaporanScreen> createState() => _DetailLaporanScreenState();
}

class _DetailLaporanScreenState extends State<DetailLaporanScreen> {
  late LaporanBantuan _laporan = widget.laporan;

  String _tanggal(DateTime date) {
    final jam = date.hour.toString().padLeft(2, '0');
    final menit = date.minute.toString().padLeft(2, '0');
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} $jam:$menit';
  }

  Item? get _item => ItemRepository.instance.byId(_laporan.id);

  /// Status penerimaan bantuan untuk laporan ini (alur Laporan -> Penerimaan).
  String _statusBantuan() {
    final diterima = PenerimaanRepository.instance
        .totalReceivedForKebutuhan(_laporan.clientId);
    if (diterima <= 0) return 'Belum diterima';
    if (_laporan.quantityInt > 0 && diterima < _laporan.quantityInt) {
      return 'Diterima $diterima dari ${_laporan.jumlah}';
    }
    return 'Sudah diterima';
  }

  Future<void> _hapusLaporan() async {
    // Jelaskan akibatnya bila bantuan untuk laporan ini sudah diterima:
    // catatan penerimaan & stok posko TIDAK ikut terhapus.
    final diterima = PenerimaanRepository.instance
        .totalReceivedForKebutuhan(_laporan.clientId);
    final yakin = await showPoskoDialog(
      context,
      title: 'Hapus laporan ini?',
      message: diterima > 0
          ? 'Laporan akan dihapus dari riwayat dan tidak bisa dikembalikan. '
              'Bantuan yang sudah diterima ($diterima ${_laporan.unit}) tetap '
              'tercatat di Penerimaan Bantuan dan stok posko tidak berubah.'
          : 'Laporan akan dihapus dari riwayat dan tidak bisa dikembalikan.',
      confirmLabel: 'Ya, hapus',
      cancelLabel: 'Batal',
    );

    if (yakin == true && mounted) {
      widget.onDelete(_laporan.id);
      Navigator.pop(context, true);
    }
  }

  Future<void> _editKeterangan() async {
    final hasil = await Navigator.push<LaporanBantuan>(
      context,
      MaterialPageRoute(
        builder: (_) => EditKeteranganScreen(laporan: _laporan),
      ),
    );
    if (hasil != null && mounted) {
      setState(() => _laporan = hasil);
      widget.onUpdate(hasil);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Laporan diperbarui')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final koordinat = _laporan.latitude == null || _laporan.longitude == null
        ? 'Koordinat belum tersedia'
        : '${_laporan.latitude!.toStringAsFixed(4)}, ${_laporan.longitude!.toStringAsFixed(4)}';

    final prioColor = switch (_laporan.prioritas.toLowerCase()) {
      'tinggi' => AppColors.urgencyHighFg,
      'sedang' => AppColors.urgencyMidFg,
      _ => AppColors.urgencyLowFg,
    };

    return Scaffold(
      appBar: PoskoAppBar(
        title: 'Detail Laporan',
        showBack: true,
        // Edit cukup lewat tombol "Edit Laporan" di bawah (tanpa ikon ganda).
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppDimens.screenPadding,
            10,
            AppDimens.screenPadding,
            28,
          ),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppDimens.cardRadius),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  // Foto kondisi lapangan dari data kebutuhan (jika ada).
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AppPhoto(
                      localPath: _item?.photoPath,
                      remoteUrl: _item?.photoUrl,
                      width: 64,
                      height: 64,
                      fallback: Container(
                        width: 64,
                        height: 64,
                        color: AppColors.primaryTint,
                        child: const Icon(
                          Icons.inventory_2_outlined,
                          size: 28,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_laporan.namaKebutuhan,
                            style: AppTextStyles.cardTitle),
                        const SizedBox(height: 2),
                        Text(_laporan.jumlah,
                            style: AppTextStyles.cardQuantity),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryTint,
                            borderRadius:
                                BorderRadius.circular(AppDimens.chipRadius),
                          ),
                          child: Text(
                            'Urgensi ${_laporan.prioritas.toLowerCase()}',
                            style: TextStyle(
                              color: prioColor,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppDimens.cardRadius),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Keterangan Tambahan',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _laporan.keterangan.isEmpty
                        ? 'Belum ada keterangan tambahan.'
                        : _laporan.keterangan,
                    style: const TextStyle(
                      height: 1.45,
                      fontSize: 15,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            PoskoBanner(
              icon: Icons.location_on_outlined,
              title: 'Koordinat GPS Posko',
              subtitle: koordinat,
              tinted: true,
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 190,
              child: PoskoOsmMap(
                latitude: _laporan.latitude ?? -0.9471,
                longitude: _laporan.longitude ?? 100.4172,
                initialZoom: 15,
                showZoomControls: true,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppDimens.cardRadius),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  _InfoRow(label: 'ID Laporan', value: _laporan.id),
                  _InfoRow(
                    label: 'Tanggal Dibuat',
                    value: _tanggal(_laporan.tanggalDibuat),
                  ),
                  _InfoRow(label: 'Dibuat Oleh', value: _laporan.dibuatOleh),
                  _InfoRow(label: 'Status Bantuan', value: _statusBantuan()),
                  // Hanya tampil jika laporan pernah diubah (bukan tanggal yang sama).
                  if (_tanggal(_laporan.terakhirDiperbarui) !=
                      _tanggal(_laporan.tanggalDibuat))
                    _InfoRow(
                      label: 'Terakhir Diperbarui',
                      value: _tanggal(_laporan.terakhirDiperbarui),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            PoskoPrimaryButton(
              label: 'Edit Laporan',
              onPressed: _editKeterangan,
            ),
            const SizedBox(height: 12),
            PoskoOutlinedButton(
              label: 'Hapus Laporan',
              isDanger: true,
              onPressed: _hapusLaporan,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 14.5, color: AppColors.muted),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
