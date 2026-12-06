import 'package:flutter/material.dart';

import '../data/item_repository.dart';
import '../models/item.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import 'posko_widgets.dart';

class UrgencyChip extends StatelessWidget {
  const UrgencyChip(this.urgency, {super.key, this.showPrefix = false});
  final Urgency urgency;
  final bool showPrefix;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (urgency) {
      Urgency.tinggi => (AppColors.urgencyHighBg, AppColors.urgencyHighFg),
      Urgency.sedang => (AppColors.urgencyMidBg, AppColors.urgencyMidFg),
      Urgency.rendah => (AppColors.urgencyLowBg, AppColors.urgencyLowFg),
    };
    final text =
        showPrefix ? 'Urgensi ${urgency.label.toLowerCase()}' : urgency.label;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppDimens.chipRadius),
      ),
      child: Text(text, style: AppTextStyles.chip.copyWith(color: fg)),
    );
  }
}

class SyncBadge extends StatelessWidget {
  const SyncBadge(this.status, {super.key, this.pill = false});
  final SyncStatus status;
  final bool pill;

  @override
  Widget build(BuildContext context) {
    final isFailed = status == SyncStatus.failed;
    final isPending = status == SyncStatus.pending;
    final pillBg = isFailed
        ? AppColors.dangerTint
        : (isPending ? AppColors.primaryTint : AppColors.onlineBg);
    final fg = isFailed
        ? AppColors.danger
        : (isPending ? AppColors.syncPendingText : AppColors.syncSent);
    final icon = isFailed
        ? Icons.error_outline_rounded
        : (isPending
            ? Icons.access_time_rounded
            : Icons.check_circle_outline_rounded);

    if (pill) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: pillBg,
          borderRadius: BorderRadius.circular(AppDimens.chipRadius),
        ),
        child: Text(
          status.label,
          style: AppTextStyles.chip.copyWith(color: fg),
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 15,
          color: isFailed ? AppColors.danger : AppColors.muted,
        ),
        const SizedBox(width: 5),
        Text(
          status.label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: isFailed ? AppColors.danger : AppColors.muted,
          ),
        ),
      ],
    );
  }
}

class ConnectionBanner extends StatelessWidget {
  const ConnectionBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable:
          Listenable.merge([AppState.instance, ItemRepository.instance]),
      builder: (context, _) {
        final mode = AppState.instance.mode;
        final pending = AppState.instance.pendingCount;
        final isOffline = mode == ConnectionMode.offline;

        final (icon, title, subtitle) = switch (mode) {
          ConnectionMode.offline => (
              Icons.wifi_off_rounded,
              'Sedang offline',
              '$pending data menunggu dikirim',
            ),
          ConnectionMode.waitingSync => (
              Icons.sync_rounded,
              'Online · mengirim data',
              'Mengirim $pending data ke server...',
            ),
          ConnectionMode.online => (
              Icons.wifi_rounded,
              'Online · tersinkron',
              pending == 0
                  ? 'Semua data sudah terkirim'
                  : '$pending data menunggu dikirim',
            ),
        };

        return PoskoBanner(
          icon: icon,
          title: title,
          subtitle: subtitle,
          tinted: isOffline,
          onTap: () {
            AppState.instance.toggleOnline();
            final nowOnline = AppState.instance.isOnline;
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(
                    nowOnline
                        ? 'Kembali online · data antrean sedang dikirim ke server'
                        : 'Mode offline · data disimpan di perangkat',
                  ),
                  backgroundColor:
                      nowOnline ? AppColors.accent : AppColors.danger,
                  duration: const Duration(seconds: 2),
                ),
              );
          },
        );
      },
    );
  }
}
