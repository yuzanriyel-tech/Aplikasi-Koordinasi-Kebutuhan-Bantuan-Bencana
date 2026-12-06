import 'package:flutter/material.dart';

import '../data/item_repository.dart';
import '../data/sync_log_repository.dart';
import '../models/sync_log.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../utils/format.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_widgets.dart';
import '../widgets/status_widgets.dart';

/// Layar Riwayat & Log Sinkronisasi (Modul C — FR-16 s.d. FR-20).
/// Menampilkan status koneksi secara real-time, ringkasan item Menunggu/Terkirim/Gagal,
/// tombol Sinkronkan / Coba Ulang, serta log aktivitas sinkronisasi tersimpan di SQLite.
class SyncLogScreen extends StatelessWidget {
  const SyncLogScreen({super.key});

  Future<void> _triggerSync(BuildContext context) async {
    if (!AppState.instance.isOnline) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Perangkat sedang offline. Aktifkan internet atau ketuk banner koneksi untuk sinkronisasi.',
            ),
            backgroundColor: AppColors.danger,
          ),
        );
      return;
    }

    final ok = await AppState.instance.syncNow();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Sinkronisasi selesai dan tercatat di log.'
                : 'Sinkronisasi belum berhasil. Coba lagi.',
          ),
          backgroundColor: ok ? AppColors.accent : AppColors.danger,
        ),
      );
  }

  Future<void> _aturServer(BuildContext context) async {
    final ctrl = TextEditingController(text: ApiService.instance.baseUrl);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Alamat Server REST API'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.url,
          decoration: poskoInputDecoration(
            hintText: 'Contoh: http://192.168.1.5:3000',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Simpan & Cek'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved == null || saved.isEmpty || !context.mounted) return;
    ApiService.instance.setBaseUrl(saved);
    final healthy = await ApiService.instance.checkHealth();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            healthy
                ? 'Terhubung ke server ${ApiService.instance.baseUrl}'
                : 'Server ${ApiService.instance.baseUrl} belum merespons',
          ),
          backgroundColor: healthy ? AppColors.accent : AppColors.danger,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const PoskoAppBar(
        title: 'Log Sinkronisasi',
        showBack: true,
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            AppState.instance,
            ApiService.instance,
            ItemRepository.instance,
            SyncLogRepository.instance,
          ]),
          builder: (context, _) {
            final itemRepo = ItemRepository.instance;
            final logs = SyncLogRepository.instance.logs;
            final syncing = AppState.instance.isSyncing;
            final pending = itemRepo.pendingCount;
            final sent = itemRepo.sentCount;
            final failed = itemRepo.failedCount;

            return ListView(
              padding: const EdgeInsets.fromLTRB(
                AppDimens.screenPadding,
                10,
                AppDimens.screenPadding,
                28,
              ),
              children: [
                const ConnectionBanner(),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppDimens.cardRadius),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.dns_outlined,
                        size: 20,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Server REST API',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.muted,
                              ),
                            ),
                            Text(
                              ApiService.instance.baseUrl,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => _aturServer(context),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.primaryDark,
                        ),
                        child: const Text('Ubah'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _SyncStatCard(
                        label: 'Menunggu',
                        value: '$pending',
                        bg: AppColors.primaryTint,
                        fg: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SyncStatCard(
                        label: 'Terkirim',
                        value: '$sent',
                        bg: AppColors.onlineBg,
                        fg: AppColors.onlineFg,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SyncStatCard(
                        label: 'Gagal',
                        value: '$failed',
                        bg: AppColors.dangerTint,
                        fg: AppColors.danger,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                PoskoPrimaryButton(
                  label: syncing
                      ? 'Menyinkronkan...'
                      : (failed > 0
                          ? 'Coba Ulang Sinkronisasi'
                          : 'Sinkronkan Sekarang'),
                  onPressed: syncing ? null : () => _triggerSync(context),
                ),
                const SizedBox(height: 22),
                const Text(
                  'Riwayat aktivitas sinkronisasi',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 10),
                if (logs.isEmpty)
                  const PoskoBanner(
                    icon: Icons.history_rounded,
                    title: 'Belum ada log sinkronisasi',
                    subtitle:
                        'Aktivitas pengiriman otomatis maupun manual akan tampil di sini.',
                    tinted: true,
                  )
                else
                  for (final log in logs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _SyncLogTile(log: log),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SyncStatCard extends StatelessWidget {
  const _SyncStatCard({
    required this.label,
    required this.value,
    required this.bg,
    required this.fg,
  });

  final String label;
  final String value;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppDimens.panelRadius),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncLogTile extends StatelessWidget {
  const _SyncLogTile({required this.log});

  final SyncLog log;

  @override
  Widget build(BuildContext context) {
    final badgeBg = log.isSuccess ? AppColors.onlineBg : AppColors.dangerTint;
    final badgeFg = log.isSuccess ? AppColors.onlineFg : AppColors.danger;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimens.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                log.isSuccess
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_off_rounded,
                size: 19,
                color: badgeFg,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  formatDateTime(log.syncedAt),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(AppDimens.chipRadius),
                ),
                child: Text(
                  log.isSuccess ? 'Berhasil' : 'Gagal',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: badgeFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            log.message,
            style: const TextStyle(
              fontSize: 13.5,
              color: AppColors.ink,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Terkirim: ${log.successCount} · Gagal: ${log.failedCount} · Total: ${log.totalAttempted}',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}
