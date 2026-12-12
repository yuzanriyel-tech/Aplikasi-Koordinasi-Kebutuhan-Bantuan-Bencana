import 'package:flutter/material.dart';

import '../data/auth_repository.dart';
import '../models/posko_location.dart';
import '../routes/app_routes.dart';
import '../services/notification_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../utils/validators.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_dialog.dart';
import '../widgets/posko_osm_map.dart';
import '../widgets/posko_widgets.dart';
import '../widgets/push_device_card.dart';

/// Layar Profil Posko (Modul Dasar — FR-03, FR-04, FR-05).
/// Memungkinkan pengguna melihat dan memperbarui data penanggung jawab,
/// nama posko, nomor kontak, dan titik lokasi GPS di peta OpenStreetMap.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _poskoController;
  late final TextEditingController _phoneController;
  late PoskoLocation _location;
  bool _submitted = false;
  String? _phoneError;

  @override
  void initState() {
    super.initState();
    final repo = AuthRepository.instance;
    final acc = repo.currentAccount;
    _nameController = TextEditingController(text: acc?.name ?? 'Koordinator Demo');
    _poskoController = TextEditingController(text: acc?.poskoName ?? 'Posko Demo');
    _phoneController = TextEditingController(text: acc?.phone ?? '081234567890');
    _location = acc?.location ?? PoskoLocation.fallback;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _poskoController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickLocation() async {
    final result = await Navigator.pushNamed<PoskoLocation>(
      context,
      AppRoutes.map,
      arguments: _location,
    );
    if (result != null && mounted) {
      setState(() => _location = result);
    }
  }

  Future<void> _save() async {
    setState(() {
      _submitted = true;
      _phoneError = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final ok = AuthRepository.instance.updateProfile(
      name: _nameController.text,
      poskoName: _poskoController.text,
      phone: _phoneController.text,
      location: _location,
    );

    if (!ok) {
      if (!mounted) return;
      setState(
        () => _phoneError = 'Nomor telepon sudah digunakan akun posko lain',
      );
      _formKey.currentState?.validate();
      return;
    }

    await NotificationService.instance.showAccountNotification(
      title: 'Profil Posko Diperbarui',
      body:
          'Data ${_poskoController.text.trim()} berhasil disimpan ke perangkat.',
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Profil posko berhasil diperbarui')),
    );
    Navigator.maybePop(context);
  }

  Future<void> _logout() async {
    final keluar = await showPoskoDialog(
      context,
      title: 'Keluar dari akun?',
      message: 'Anda akan keluar dan kembali ke halaman Masuk.',
      confirmLabel: 'Keluar',
      cancelLabel: 'Batal',
    );
    if (keluar != true || !mounted) return;
    AuthRepository.instance.logout();
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.login,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final coords =
        '${_location.latitude.toStringAsFixed(5)}, ${_location.longitude.toStringAsFixed(5)}';

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const PoskoAppBar(
        title: 'Profil Posko',
        showBack: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppDimens.screenPadding,
            12,
            AppDimens.screenPadding,
            28,
          ),
          child: Form(
            key: _formKey,
            autovalidateMode: _submitted
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.primaryTint,
                    borderRadius: BorderRadius.circular(AppDimens.panelRadius),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.local_hospital_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _poskoController.text.trim().isEmpty
                                  ? 'Posko Bencana'
                                  : _poskoController.text.trim(),
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              // Koordinat cukup ditampilkan di bawah peta.
                              'Peran: Posko Bencana',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                PoskoTextField(
                  controller: _nameController,
                  label: 'Nama penanggung jawab',
                  hintText: 'Masukkan nama koordinator posko',
                  textInputAction: TextInputAction.next,
                  validator: (value) => Validators.minLength(
                    value,
                    3,
                    fieldName: 'Nama penanggung jawab',
                  ),
                ),
                const SizedBox(height: 16),
                PoskoTextField(
                  controller: _poskoController,
                  label: 'Nama posko',
                  hintText: 'Contoh: Posko Balai Desa Melati',
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() {}),
                  validator: (value) => Validators.minLength(
                    value,
                    3,
                    fieldName: 'Nama posko',
                  ),
                ),
                const SizedBox(height: 16),
                PoskoTextField(
                  controller: _phoneController,
                  label: 'Nomor telepon kontak',
                  hintText: 'Contoh: 081234567890',
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  validator: (value) => Validators.phone(value) ?? _phoneError,
                  onChanged: (_) {
                    if (_phoneError != null) {
                      setState(() => _phoneError = null);
                    }
                  },
                ),
                const SizedBox(height: 20),
                const PoskoFieldLabel('Lokasi posko (GPS & Peta)'),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppDimens.panelRadius),
                  child: SizedBox(
                    height: 165,
                    child: PoskoOsmMap(
                      latitude: _location.latitude,
                      longitude: _location.longitude,
                      interactive: false,
                      showZoomControls: false,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        coords,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.muted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _pickLocation,
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: const Text('Ubah lokasi'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primaryDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                PoskoPrimaryButton(
                  label: 'Simpan Perubahan',
                  onPressed: _save,
                ),
                const SizedBox(height: 12),
                PoskoOutlinedButton(
                  label: 'Keluar Akun',
                  isDanger: true,
                  onPressed: _logout,
                ),
                const SizedBox(height: 22),
                const PushDeviceCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
