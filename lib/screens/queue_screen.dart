import 'package:flutter/material.dart';

import '../data/item_repository.dart';
import '../models/item.dart';
import '../routes/app_routes.dart';
import '../services/lokasi_service.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../widgets/need_card.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_bottom_nav.dart';
import '../widgets/posko_dialog.dart';
import '../widgets/posko_widgets.dart';
import '../widgets/status_widgets.dart';

enum _QueueFilter {
  all('Semua'),
  highUrgency('Urgensi tinggi'),
  failed('Gagal');

  const _QueueFilter(this.label);
  final String label;
}

/// Halaman Antrean Sinkronisasi (Modul B — FR-11 s.d. FR-15).
/// Menampilkan data pending/gagal yang diurutkan berdasarkan prioritas urgensi,
/// filter antrean, koordinat + tombol eksplisit Perbarui GPS, serta akses Log Sinkronisasi.
class QueueScreen extends StatefulWidget {
  const QueueScreen({super.key});

  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  _QueueFilter _filter = _QueueFilter.all;

  List<Item> _applyFilter(List<Item> items) {
    return switch (_filter) {
      _QueueFilter.all => items,
      _QueueFilter.highUrgency =>
        items.where((e) => e.urgency == Urgency.tinggi).toList(growable: false),
      _QueueFilter.failed => items
          .where((e) => e.syncStatus == SyncStatus.failed)
          .toList(growable: false),
    };
  }

  Future<void> _confirmDelete(BuildContext context, Item item) async {
    final confirmed = await showPoskoDialog(
      context,
      title: 'Hapus kebutuhan ini?',
      message:
          'Data akan dihapus dari antrean lokal dan tidak bisa dikembalikan.',
      confirmLabel: 'Ya, hapus',
      cancelLabel: 'Batal',
    );
    if (confirmed != true || !context.mounted) return;
    ItemRepository.instance.remove(item.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Data dihapus dari antrean')),
      );
  }

  Future<void> _refreshGps(BuildContext context, Item item) async {
    try {
      final pos = await LokasiService().ambilLokasiTerbaru();
      if (!context.mounted) return;
      ItemRepository.instance.update(
        item.copyWith(
          latitude: pos.latitude,
          longitude: pos.longitude,
        ),
      );
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Koordinat GPS ${item.title} diperbarui (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)})',
            ),
          ),
        );
    } catch (e) {
      if (!context.mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              msg.isEmpty
                  ? 'GPS tidak tersedia, tetap menggunakan koordinat posko tersimpan.'
                  : msg,
            ),
            backgroundColor: AppColors.danger,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PoskoAppBar(
        title: 'Antrean Sinkronisasi',
        actions: [
          IconButton(
            tooltip: 'Log Sinkronisasi',
            icon: const Icon(
              Icons.history_rounded,
              color: AppColors.ink,
              size: 25,
            ),
            onPressed: () => Navigator.pushNamed(context, AppRoutes.syncLogs),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable:
              Listenable.merge([ItemRepository.instance, AppState.instance]),
          builder: (context, _) {
            final allPending = ItemRepository.instance.pendingItems;
            final filtered = _applyFilter(allPending);
            final online = AppState.instance.isOnline;
            final syncing = AppState.instance.isSyncing;
            // Kirim berjalan otomatis; tombol hanya untuk coba ulang data
            // yang GAGAL (FR-17), bukan tombol kirim biasa.
            final failed = ItemRepository.instance.failedCount;
            final canRetry = online && failed > 0 && !syncing;

            return ListView(
              padding: const EdgeInsets.fromLTRB(
                AppDimens.screenPadding,
                10,
                AppDimens.screenPadding,
                24,
              ),
              children: [
                const ConnectionBanner(),
                if (syncing) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: const LinearProgressIndicator(
                      minHeight: 8,
                      color: AppColors.primary,
                      backgroundColor: Color(0xFFF3F4F6),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final option in _QueueFilter.values) ...[
                        _QueueFilterPill(
                          label: option.label,
                          selected: option == _filter,
                          onTap: () => setState(() => _filter = option),
                        ),
                        if (option != _QueueFilter.values.last)
                          const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (allPending.isEmpty)
                  const PoskoBanner(
                    icon: Icons.check_circle_outline_rounded,
                    title: 'Antrean kosong',
                    subtitle: 'Data baru masuk ke sini saat kamu offline',
                    tinted: true,
                  )
                else if (filtered.isEmpty)
                  PoskoBanner(
                    icon: Icons.filter_list_off_rounded,
                    title: 'Tidak ada data pada filter "${_filter.label}"',
                    subtitle:
                        'Pilih filter "Semua" untuk melihat seluruh antrean lokal.',
                    tinted: true,
                  )
                else
                  for (final item in filtered)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: NeedCard(
                        item: item,
                        showMeta: true,
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.detail,
                          arguments: item,
                        ),
                        onRefreshGps: syncing
                            ? null
                            : () => _refreshGps(context, item),
                        onEdit: syncing
                            ? null
                            : () => Navigator.pushNamed(
                                  context,
                                  AppRoutes.requirementEdit,
                                  arguments: item,
                                ),
                        onDelete: syncing
                            ? null
                            : () => _confirmDelete(context, item),
                      ),
                    ),
                if (canRetry) ...[
                  const SizedBox(height: 16),
                  PoskoPrimaryButton(
                    // FR-17: opsi coba ulang saat ada data yang gagal terkirim.
                    label: 'Coba Kirim Ulang Sekarang',
                    onPressed: () async {
                      final ok = await AppState.instance.syncNow();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? 'Berhasil terkirim · data masuk ke menu Laporan & Log Sinkronisasi'
                                  : 'Masih gagal · aplikasi tetap mencoba otomatis',
                            ),
                            backgroundColor:
                                ok ? AppColors.accent : AppColors.danger,
                          ),
                        );
                    },
                  ),
                ],
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: const PoskoBottomNav(currentIndex: 2),
    );
  }
}

class _QueueFilterPill extends StatelessWidget {
  const _QueueFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.primaryTint,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: selected ? AppColors.surface : AppColors.primaryDark,
          ),
        ),
      ),
    );
  }
}
