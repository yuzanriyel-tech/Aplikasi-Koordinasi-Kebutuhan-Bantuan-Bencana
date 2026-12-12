import 'package:flutter/material.dart';

import '../data/penerimaan_repository.dart';
import '../models/laporan_bantuan.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_bottom_nav.dart';
import '../widgets/posko_widgets.dart';
import 'detail_laporan_screen.dart';
import 'edit_keterangan_screen.dart';

class RiwayatLaporanScreen extends StatefulWidget {
  final List<LaporanBantuan> laporan;
  final ValueChanged<LaporanBantuan> onUpdate;
  final ValueChanged<String> onDelete;

  const RiwayatLaporanScreen({
    super.key,
    required this.laporan,
    required this.onUpdate,
    required this.onDelete,
  });

  @override
  State<RiwayatLaporanScreen> createState() => _RiwayatLaporanScreenState();
}

class _RiwayatLaporanScreenState extends State<RiwayatLaporanScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Color _warnaTeksPrioritas(String prioritas) {
    switch (prioritas.toLowerCase()) {
      case 'tinggi':
        return AppColors.urgencyHighFg;
      case 'sedang':
        return AppColors.urgencyMidFg;
      default:
        return AppColors.urgencyLowFg;
    }
  }

  Future<void> _bukaEdit(LaporanBantuan item) async {
    final hasil = await Navigator.push<LaporanBantuan>(
      context,
      MaterialPageRoute(
        builder: (_) => EditKeteranganScreen(laporan: item),
      ),
    );
    if (hasil != null && mounted) {
      widget.onUpdate(hasil);
      setState(() {});
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Laporan diperbarui')),
        );
    }
  }

  Future<void> _bukaDetail(LaporanBantuan item) async {
    final dihapus = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => DetailLaporanScreen(
          laporan: item,
          onUpdate: widget.onUpdate,
          onDelete: widget.onDelete,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {});
    if (dihapus == true) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Laporan berhasil dihapus')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasil = widget.laporan.where((item) {
      final query = _query.toLowerCase();
      return item.namaKebutuhan.toLowerCase().contains(query) ||
          item.keterangan.toLowerCase().contains(query) ||
          item.dibuatOleh.toLowerCase().contains(query);
    }).toList()
      ..sort((a, b) => b.terakhirDiperbarui.compareTo(a.terakhirDiperbarui));

    final sudahDiterima =
        widget.laporan.where((l) => _sudahDiterimaPenuh(l)).length;
    final menunggu = widget.laporan.length - sudahDiterima;

    return Scaffold(
      appBar: const PoskoAppBar(title: 'Laporan'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppDimens.screenPadding,
            10,
            AppDimens.screenPadding,
            24,
          ),
          children: [
            PoskoBanner(
              icon: Icons.receipt_long_outlined,
              title: '${widget.laporan.length} laporan terkirim',
              // Ringkasan status bantuan (bukan mengulang kata "terkirim").
              subtitle: widget.laporan.isEmpty
                  ? 'Kebutuhan yang sudah terkirim muncul di sini'
                  : '$menunggu menunggu bantuan · $sudahDiterima sudah diterima',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _searchController,
              style: AppTextStyles.input,
              onChanged: (value) => setState(() => _query = value.trim()),
              decoration: poskoInputDecoration(
                hintText: 'Cari nama kebutuhan atau keterangan...',
                suffixIcon: _query.isEmpty
                    ? const Icon(Icons.search, size: 22, color: AppColors.muted)
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Riwayat laporan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 10),
            if (hasil.isEmpty)
              const PoskoBanner(
                icon: Icons.check_circle_outline_rounded,
                title: 'Belum ada laporan',
                subtitle: 'Kebutuhan yang sudah terkirim muncul di sini',
                tinted: true,
              )
            else
              for (final item in hasil)
                _buildReportCard(item),
          ],
        ),
      ),
      bottomNavigationBar: const PoskoBottomNav(currentIndex: 4),
    );
  }

  Widget _buildReportCard(LaporanBantuan item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimens.cardRadius),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppDimens.cardRadius),
          onTap: () => _bukaDetail(item),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Row(
              children: [
                Container(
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
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.namaKebutuhan,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.cardTitle,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.keterangan.trim().isNotEmpty
                            ? '${item.jumlah} · ${item.keterangan}'
                            : item.jumlah,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.cardQuantity,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            _sudahDiterimaPenuh(item)
                                ? Icons.check_circle_outline_rounded
                                : Icons.hourglass_empty_rounded,
                            size: 15,
                            color: _sudahDiterimaPenuh(item)
                                ? AppColors.accent
                                : AppColors.muted,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              _statusPenerimaan(item),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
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
                          'Urgensi ${item.prioritas.toLowerCase()}',
                          style: TextStyle(
                            color: _warnaTeksPrioritas(item.prioritas),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                PoskoActionCircle(
                  icon: Icons.edit_outlined,
                  tooltip: 'Edit Laporan',
                  onTap: () => _bukaEdit(item),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _sudahDiterimaPenuh(LaporanBantuan item) {
    final diterima = PenerimaanRepository.instance
        .totalReceivedForKebutuhan(item.clientId);
    return diterima > 0 &&
        (item.quantityInt <= 0 || diterima >= item.quantityInt);
  }

  /// Status bantuan untuk laporan ini, agar alur Laporan -> Penerimaan jelas.
  String _statusPenerimaan(LaporanBantuan item) {
    final diterima = PenerimaanRepository.instance
        .totalReceivedForKebutuhan(item.clientId);
    if (diterima <= 0) return 'Bantuan belum diterima';
    if (item.quantityInt > 0 && diterima < item.quantityInt) {
      return 'Diterima $diterima dari ${item.jumlah}';
    }
    return 'Bantuan sudah diterima';
  }
}
