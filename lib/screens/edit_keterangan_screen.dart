import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../models/laporan_bantuan.dart';
import '../services/lokasi_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_widgets.dart';

class EditKeteranganScreen extends StatefulWidget {
  final LaporanBantuan laporan;

  const EditKeteranganScreen({super.key, required this.laporan});

  @override
  State<EditKeteranganScreen> createState() => _EditKeteranganScreenState();
}

class _EditKeteranganScreenState extends State<EditKeteranganScreen> {
  final _formKey = GlobalKey<FormState>();
  final _keteranganController = TextEditingController();
  final _lokasiService = LokasiService();

  Position? _lokasiTerbaru;
  bool _mengambilLokasi = false;
  bool _menyimpan = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _keteranganController.text = widget.laporan.keterangan;
    // FR-24: koordinat GPS direkam ulang OTOMATIS saat laporan diperbarui.
    // Tombol GPS tetap ada untuk mengulang bila posisi belum akurat.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ambilGps(otomatis: true);
    });
  }

  @override
  void dispose() {
    _keteranganController.dispose();
    super.dispose();
  }

  Future<void> _ambilGps({bool otomatis = false}) async {
    setState(() => _mengambilLokasi = true);
    try {
      final position = await _lokasiService.ambilLokasiTerbaru();
      if (!mounted) return;
      setState(() => _lokasiTerbaru = position);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              otomatis
                  ? 'Koordinat GPS terbaru direkam otomatis'
                  : 'Koordinat GPS direkam ulang',
            ),
          ),
        );
    } catch (_) {
      // Saat otomatis & GPS mati/izin ditolak: diam saja, pakai koordinat lama.
      if (!mounted || otomatis) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Menggunakan koordinat posko tersimpan'),
            backgroundColor: AppColors.danger,
          ),
        );
    } finally {
      if (mounted) setState(() => _mengambilLokasi = false);
    }
  }

  Future<void> _simpan() async {
    setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) return;

    setState(() => _menyimpan = true);
    final lat =
        _lokasiTerbaru?.latitude ?? widget.laporan.latitude ?? -0.9471;
    final lon =
        _lokasiTerbaru?.longitude ?? widget.laporan.longitude ?? 100.4172;

    final laporanBaru = widget.laporan.copyWith(
      keterangan: _keteranganController.text.trim(),
      latitude: lat,
      longitude: lon,
      terakhirDiperbarui: DateTime.now(),
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    setState(() => _menyimpan = false);
    Navigator.pop(context, laporanBaru);
  }

  @override
  Widget build(BuildContext context) {
    final lat =
        _lokasiTerbaru?.latitude ?? widget.laporan.latitude ?? -0.9471;
    final lon =
        _lokasiTerbaru?.longitude ?? widget.laporan.longitude ?? 100.4172;
    final coords = '${lat.toStringAsFixed(4)}, ${lon.toStringAsFixed(4)}';

    return Scaffold(
      appBar: const PoskoAppBar(title: 'Edit Laporan', showBack: true),
      body: SafeArea(
        child: Form(
          key: _formKey,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppDimens.screenPadding,
              12,
              AppDimens.screenPadding,
              24,
            ),
            children: [
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppDimens.cardRadius),
                  border: Border.all(color: AppColors.border),
                ),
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
                            widget.laporan.namaKebutuhan,
                            style: AppTextStyles.cardTitle,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.laporan.jumlah,
                            style: AppTextStyles.cardQuantity,
                          ),
                          const SizedBox(height: 4),
                          const Row(
                            children: [
                              Icon(
                                Icons.check_circle_outline_rounded,
                                size: 15,
                                color: AppColors.muted,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Terkirim',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              PoskoTextField(
                controller: _keteranganController,
                label: 'Keterangan Tambahan',
                hintText: 'Contoh: Stok menipis, butuh tambahan',
                maxLines: 3,
                validator: (value) {
                  final text = (value ?? '').trim();
                  if (text.isEmpty) {
                    return 'Keterangan tidak boleh kosong.';
                  }
                  if (text.length < 5) {
                    return 'Keterangan minimal 5 karakter.';
                  }
                  if (text.length > 200) {
                    return 'Keterangan maksimal 200 karakter.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              PoskoBanner(
                icon: Icons.location_on_outlined,
                title: _mengambilLokasi
                    ? 'Merekam ulang koordinat GPS...'
                    : 'Koordinat GPS direkam ulang',
                subtitle: coords,
                tinted: true,
                onTap: _mengambilLokasi ? null : _ambilGps,
              ),
              const SizedBox(height: 24),
              PoskoPrimaryButton(
                label: _menyimpan ? 'Menyimpan...' : 'Simpan Perubahan',
                onPressed: (_menyimpan || _mengambilLokasi) ? null : _simpan,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
