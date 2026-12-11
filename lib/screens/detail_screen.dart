import 'package:flutter/material.dart';

import '../models/item.dart';
import '../routes/app_routes.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../utils/format.dart';
import '../widgets/app_photo.dart';
import '../widgets/need_card.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_osm_map.dart';
import '../widgets/posko_widgets.dart';

class DetailScreen extends StatefulWidget {
  final Item item;

  const DetailScreen({super.key, required this.item});

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  String? _catatan;

  Future<void> _bukaFormCatatan() async {
    final hasil = await Navigator.pushNamed<String>(
      context,
      AppRoutes.catatanForm,
    );
    if (!mounted || hasil == null) return;
    setState(() => _catatan = hasil);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Catatan berhasil disimpan')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;

    return Scaffold(
      appBar: PoskoAppBar(
        title: item.title,
        showBack: true,
        actions: const [ConnectionStatus()],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppDimens.screenPadding,
            10,
            AppDimens.screenPadding,
            24,
          ),
          children: [
            NeedCard(
              item: item,
              showMeta: true,
              onEdit: () => Navigator.pushNamed(
                context,
                AppRoutes.requirementEdit,
                arguments: item,
              ),
            ),
            if (item.hasAnyPhoto) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AppPhoto(
                  localPath: item.photoPath,
                  remoteUrl: item.photoUrl,
                  height: 200,
                  width: double.infinity,
                  fallback: const SizedBox.shrink(),
                ),
              ),
            ],
            const SizedBox(height: 14),
            PoskoBanner(
              icon: Icons.location_on_outlined,
              title: 'Koordinat GPS Posko',
              subtitle:
                  '${item.latitude.toStringAsFixed(4)}, ${item.longitude.toStringAsFixed(4)} · ${formatDateTime(item.createdAt)}',
              tinted: true,
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 190,
              child: PoskoOsmMap(
                latitude: item.latitude,
                longitude: item.longitude,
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Keterangan',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.description,
                    style: const TextStyle(
                      fontSize: 15,
                      color: AppColors.muted,
                      height: 1.45,
                    ),
                  ),
                  if (_catatan != null) ...[
                    const Divider(height: 24, color: AppColors.border),
                    Text(
                      'Catatan: $_catatan',
                      style: const TextStyle(
                        fontSize: 15,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            PoskoPrimaryButton(
              label: 'Tulis Catatan',
              onPressed: _bukaFormCatatan,
            ),
          ],
        ),
      ),
    );
  }
}
