import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/push_service.dart';
import '../theme/app_colors.dart';

/// Menampilkan status izin notifikasi dan Firebase Installation ID (FID)
/// perangkat. FID disalin ke Firebase console untuk mengirim pesan uji.
class PushDeviceCard extends StatelessWidget {
  const PushDeviceCard({super.key});

  String _statusLabel(AuthorizationStatus? status) {
    if (status == AuthorizationStatus.authorized) return 'Diizinkan';
    if (status == AuthorizationStatus.denied) {
      return 'Ditolak (aktifkan di Pengaturan HP)';
    }
    if (status == AuthorizationStatus.provisional) return 'Izin sementara';
    if (status == AuthorizationStatus.notDetermined) return 'Belum ditentukan';
    return 'Belum diketahui';
  }

  @override
  Widget build(BuildContext context) {
    final push = PushService.instance;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.mutedSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderWarm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.notifications_active_outlined,
                  size: 18, color: AppColors.primary),
              SizedBox(width: 6),
              Text(
                'Push Notification',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<AuthorizationStatus?>(
            valueListenable: push.authorizationStatus,
            builder: (context, status, _) => Text(
              'Izin notifikasi: ${_statusLabel(status)}',
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ),
          const SizedBox(height: 4),
          ValueListenableBuilder<bool>(
            valueListenable: push.serverLinked,
            builder: (context, linked, _) => Text(
              linked
                  ? 'Terhubung ke server: Ya'
                  : 'Terhubung ke server: Belum (login & online dulu)',
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<String?>(
            valueListenable: push.installationId,
            builder: (context, id, _) {
              if (id == null) {
                return const Text(
                  'Mendaftarkan perangkat ke FCM...',
                  style: TextStyle(fontSize: 13, color: AppColors.muted),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    id,
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: id));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Installation ID berhasil disalin'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Salin Installation ID'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primaryDark,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
