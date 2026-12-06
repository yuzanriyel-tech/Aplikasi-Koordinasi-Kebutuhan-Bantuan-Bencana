import 'package:flutter/material.dart';

import '../data/distribution_repository.dart';
import '../data/penerimaan_repository.dart';
import '../models/stok_barang.dart';
import '../routes/app_routes.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_bottom_nav.dart';
import '../widgets/posko_widgets.dart';

/// Rekap Stok Posko (Modul E — FR-27):
/// Dihitung otomatis dari Penerimaan Bantuan (Modul D) dikurangi Penyaluran.
class RekapStokScreen extends StatelessWidget {
  final List<StokBarang>? stok;

  const RekapStokScreen({super.key, this.stok});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PoskoAppBar(
        title: 'Rekap Stok Posko',
        showBack: true,
        actions: [
          IconButton(
            tooltip: 'Terima Bantuan',
            icon: const Icon(Icons.move_to_inbox_rounded,
                color: AppColors.primary, size: 25),
            onPressed: () => Navigator.pushNamed(context, AppRoutes.receiveAid),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            PenerimaanRepository.instance,
            DistributionRepository.instance,
          ]),
          builder: (context, _) {
            final items = stok ?? DistributionRepository.instance.stok;
            final totalPenerimaan = PenerimaanRepository.instance.items.length;

            return ListView(
              padding: const EdgeInsets.fromLTRB(
                AppDimens.screenPadding,
                10,
                AppDimens.screenPadding,
                24,
              ),
              children: [
                PoskoBanner(
                  icon: Icons.inventory_2_outlined,
                  title: '${items.length} jenis barang di stok posko',
                  subtitle:
                      'Dihitung dari $totalPenerimaan catatan bantuan diterima dikurangi penyaluran',
                  tinted: true,
                ),
                const SizedBox(height: 14),
                if (items.isEmpty)
                  const PoskoBanner(
                    icon: Icons.info_outline_rounded,
                    title: 'Stok posko masih kosong',
                    subtitle:
                        'Catat penerimaan bantuan melalui menu Terima Bantuan agar otomatis menambah stok posko.',
                    tinted: true,
                  )
                else
                  for (final b in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _kartu(b),
                    ),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: const PoskoBottomNav(currentIndex: 3),
    );
  }

  Widget _kartu(StokBarang b) {
    final ratio = b.awal > 0 ? (b.sisa / b.awal).clamp(0.0, 1.0) : 0.0;
    final kritis = b.kritis;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimens.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(b.nama, style: AppTextStyles.cardTitle),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primaryTint,
                  borderRadius: BorderRadius.circular(AppDimens.chipRadius),
                ),
                child: Text(
                  kritis ? 'Stok kritis' : 'Aman',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: kritis ? AppColors.danger : AppColors.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Sisa ${b.sisa} dari ${b.awal} ${b.satuan} · Tersalur ${b.tersalur} ${b.satuan}',
            style: const TextStyle(color: AppColors.muted, fontSize: 14),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 9,
              color: kritis ? AppColors.danger : AppColors.primary,
              backgroundColor: const Color(0xFFF3F4F6),
            ),
          ),
        ],
      ),
    );
  }
}
