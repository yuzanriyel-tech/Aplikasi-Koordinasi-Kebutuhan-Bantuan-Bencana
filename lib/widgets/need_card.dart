import 'dart:io';

import 'package:flutter/material.dart';

import '../models/item.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../utils/format.dart';
import 'posko_widgets.dart';
import 'status_widgets.dart';

/// Kartu kebutuhan bantuan sesuai gaya .cd pada prototipe HTML dengan ukuran teks lebih besar.
class NeedCard extends StatelessWidget {
  const NeedCard({
    super.key,
    required this.item,
    this.onTap,
    this.onEdit,
    this.onDelete,
    this.onRefreshGps,
    this.showMeta = false,
  });

  final Item item;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onRefreshGps;
  final bool showMeta;

  Widget _buildThumbnail() {
    final fallback = Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(
        Icons.inventory_2_outlined,
        size: 26,
        color: AppColors.primary,
      ),
    );

    if (item.photoPath == null) return fallback;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.file(
        File(item.photoPath!),
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimens.cardRadius),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _buildThumbnail(),
              const SizedBox(width: 14),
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
                      item.note.trim().isNotEmpty
                          ? '${item.subtitle} · ${item.note}'
                          : item.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.cardQuantity,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        SyncBadge(item.syncStatus),
                        if (showMeta) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '· ${formatDateTime(item.createdAt)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (showMeta) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 14,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'GPS ${item.latitude.toStringAsFixed(4)}, ${item.longitude.toStringAsFixed(4)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                          if (onRefreshGps != null)
                            InkWell(
                              onTap: onRefreshGps,
                              borderRadius: BorderRadius.circular(10),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.my_location_rounded,
                                      size: 13,
                                      color: AppColors.primaryDark,
                                    ),
                                    SizedBox(width: 3),
                                    Text(
                                      'Perbarui GPS',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                    ],
                    Row(
                      children: [
                        UrgencyChip(item.urgency),
                        const SizedBox(width: 6),
                        Text(
                          'Urgensi ${item.urgency.label.toLowerCase()}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: switch (item.urgency) {
                              Urgency.tinggi => AppColors.urgencyHighFg,
                              Urgency.sedang => AppColors.urgencyMidFg,
                              Urgency.rendah => AppColors.urgencyLowFg,
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onEdit != null) ...[
                const SizedBox(width: 8),
                PoskoActionCircle(
                  icon: Icons.edit_outlined,
                  tooltip: 'Ubah',
                  onTap: onEdit!,
                ),
              ],
              if (onDelete != null) ...[
                const SizedBox(width: 8),
                PoskoActionCircle(
                  icon: Icons.delete_outline,
                  tooltip: 'Hapus',
                  onTap: onDelete!,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
