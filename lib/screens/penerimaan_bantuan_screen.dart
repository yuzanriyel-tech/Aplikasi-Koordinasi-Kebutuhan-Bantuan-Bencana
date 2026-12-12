import 'package:flutter/material.dart';

import '../data/distribution_repository.dart';
import '../data/item_repository.dart';
import '../data/penerimaan_repository.dart';
import '../models/item.dart';
import '../models/laporan_bantuan.dart';
import '../models/penerimaan.dart';
import '../models/stok_barang.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../utils/format.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_dialog.dart';
import '../widgets/posko_widgets.dart';
import 'receive_aid_form_screen.dart';

/// Halaman khusus Penerimaan Bantuan (Modul D — FR-25).
/// Menampilkan daftar kebutuhan terkirim untuk dikonfirmasi penerimaannya
/// serta riwayat bantuan masuk yang otomatis menambah Rekap Stok Posko.
class PenerimaanBantuanScreen extends StatelessWidget {
  const PenerimaanBantuanScreen({super.key});

  Future<void> _bukaFormTerima(
    BuildContext context, {
    Item? fromItem,
  }) async {
    final hasil = await Navigator.push<PenerimaanBantuan>(
      context,
      MaterialPageRoute(
        builder: (_) => ReceiveAidFormScreen(
          fromReport: fromItem != null ? LaporanBantuan.fromItem(fromItem) : null,
        ),
      ),
    );
    if (hasil == null || !context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Penerimaan ${hasil.jenisBarang} (${hasil.jumlahDiterima} ${hasil.satuan}) dicatat · stok posko bertambah',
          ),
        ),
      );
  }

  Future<void> _konfirmasiHapus(
    BuildContext context,
    PenerimaanBantuan p,
  ) async {
    // Cegah stok tidak masuk akal (NFR-06): penerimaan tidak boleh dihapus
    // jika barangnya sudah disalurkan lebih dari sisa penerimaan lain.
    final key = p.jenisBarang.trim().toLowerCase();
    StokBarang? stok;
    for (final b in DistributionRepository.instance.stok) {
      if (b.nama.trim().toLowerCase() == key) stok = b;
    }
    if (stok != null && stok.awal - p.jumlahDiterima < stok.tersalur) {
      await showPoskoDialog(
        context,
        title: 'Tidak bisa dihapus',
        message:
            '${stok.nama} sudah disalurkan ${stok.tersalur} ${stok.satuan}. '
            'Jika penerimaan ini dihapus, stok menjadi minus. '
            'Ubah atau hapus data penyalurannya di menu Distribusi terlebih dahulu.',
        confirmLabel: 'Mengerti',
      );
      return;
    }
    if (!context.mounted) return;
    final confirmed = await showPoskoDialog(
      context,
      title: 'Hapus catatan penerimaan?',
      message:
          'Catatan penerimaan ${p.jenisBarang} (${p.jumlahDiterima} ${p.satuan}) akan dihapus dan stok posko menyesuaikan.',
      confirmLabel: 'Ya, hapus',
      cancelLabel: 'Batal',
    );
    if (confirmed != true || !context.mounted) return;
    PenerimaanRepository.instance.remove(p.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Catatan penerimaan dihapus')),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: PoskoAppBar(
        title: 'Penerimaan Bantuan',
        showBack: true,
        // Rekap Stok dibuka lewat kartu ringkasan di bawah (satu pintu saja).
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            PenerimaanRepository.instance,
            ItemRepository.instance,
          ]),
          builder: (context, _) {
            final penerimaan = PenerimaanRepository.instance.items;
            // Hanya kebutuhan terkirim yang bantuannya BELUM diterima penuh.
            // Setelah diterima penuh, kebutuhan hilang dari daftar ini dan
            // tercatat di "Riwayat bantuan diterima".
            final sentNeeds = ItemRepository.instance.sentItems
                .where((item) => _sisa(item) > 0)
                .toList(growable: false);

            return ListView(
              padding: const EdgeInsets.fromLTRB(
                AppDimens.screenPadding,
                10,
                AppDimens.screenPadding,
                92,
              ),
              children: [
                // Penjelas alur (bukan tombol): jumlah penerimaan sudah
                // terlihat di daftar bawah, Rekap Stok dibuka dari Distribusi.
                const PoskoBanner(
                  icon: Icons.move_to_inbox_rounded,
                  title: 'Bantuan masuk menambah stok',
                  subtitle: 'Stok bisa dilihat di menu Distribusi → Rekap Stok Posko',
                  tinted: true,
                ),
                if (sentNeeds.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text(
                    'Menunggu bantuan datang',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Kebutuhan yang sudah terkirim. Ketuk Terima saat bantuannya tiba di posko.',
                    style: TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                  const SizedBox(height: 10),
                  for (final item in sentNeeds)
                    _buildSentNeedCard(context, item),
                ],
                const SizedBox(height: 18),
                const Text(
                  'Riwayat bantuan diterima',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 10),
                if (penerimaan.isEmpty)
                  const PoskoBanner(
                    icon: Icons.info_outline_rounded,
                    title: 'Belum ada bantuan diterima',
                    subtitle:
                        'Ketuk + Terima Bantuan untuk mencatat bantuan yang masuk ke posko.',
                    tinted: true,
                  )
                else
                  for (final p in penerimaan)
                    _buildReceivedCard(context, p),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _bukaFormTerima(context),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        icon: const Icon(Icons.add, size: 22),
        label: const Text(
          'Terima Bantuan',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  /// Jumlah yang belum diterima dari sebuah kebutuhan (tidak pernah negatif).
  static int _sisa(Item item) {
    final received = PenerimaanRepository.instance
        .totalReceivedForKebutuhan(item.clientId);
    final sisa = item.quantity - received;
    return sisa > 0 ? sisa : 0;
  }

  Widget _buildSentNeedCard(BuildContext context, Item item) {
    final received = PenerimaanRepository.instance
        .totalReceivedForKebutuhan(item.clientId);
    final sisa = _sisa(item);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimens.cardRadius),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: AppColors.primaryTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.inventory_2_outlined,
                color: AppColors.primary,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.cardTitle,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    received > 0
                        ? 'Diterima $received dari ${item.subtitle} · sisa $sisa'
                        : 'Diminta ${item.subtitle}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => _bukaFormTerima(context, fromItem: item),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryTint,
                foregroundColor: AppColors.primaryDark,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                minimumSize: const Size(0, 36),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Terima',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReceivedCard(BuildContext context, PenerimaanBantuan p) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimens.cardRadius),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: AppColors.onlineBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.move_to_inbox_rounded,
                color: AppColors.onlineFg,
                size: 25,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.jenisBarang,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.cardTitle,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '+${p.jumlahDiterima} ${p.satuan}',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.onlineFg,
                    ),
                  ),
                  if (p.catatan.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      p.catatan,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    formatDateTime(p.receivedAt),
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            PoskoActionCircle(
              icon: Icons.delete_outline,
              tooltip: 'Hapus',
              isDanger: true,
              onTap: () => _konfirmasiHapus(context, p),
            ),
          ],
        ),
      ),
    );
  }
}
