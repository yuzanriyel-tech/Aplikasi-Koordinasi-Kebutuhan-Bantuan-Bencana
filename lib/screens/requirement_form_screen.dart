import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../data/auth_repository.dart';
import '../data/item_repository.dart';
import '../data/penerimaan_repository.dart';
import '../models/item.dart';
import '../services/notification_service.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../utils/validators.dart';
import '../widgets/app_photo.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_dialog.dart';
import '../widgets/posko_widgets.dart';
import '../widgets/satuan_field.dart';

/// Form kebutuhan dengan kamera aktif untuk foto kondisi lapangan (Modul A — FR-06 s.d. FR-10).
class RequirementFormScreen extends StatefulWidget {
  const RequirementFormScreen({super.key, this.item});
  final Item? item;

  @override
  State<RequirementFormScreen> createState() => _RequirementFormScreenState();
}

class _RequirementFormScreenState extends State<RequirementFormScreen> {
  static const _batasFotoBytes = 1024 * 1024; // NFR-13: maksimal 1 MB

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _quantityController = TextEditingController();
  final _noteController = TextEditingController();
  final _repository = ItemRepository();
  final _picker = ImagePicker();

  String? _selectedUnit;
  Urgency? _urgency;
  bool _urgencyError = false;
  bool _photoError = false;
  bool _submitted = false;
  bool _hasPhoto = false;
  String? _photoPath;
  String? _photoUrl;

  bool get _isEdit => widget.item != null;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    if (item != null) {
      _titleController.text = item.title;
      _quantityController.text = '${item.quantity}';
      _selectedUnit = item.unit;
      _noteController.text = item.note;
      _urgency = item.urgency;
      _hasPhoto = item.hasPhoto;
      _photoPath = item.photoPath;
      _photoUrl = item.photoUrl;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _quantityController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _pesan(String teks) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(teks),
          backgroundColor: AppColors.danger,
        ),
      );
  }

  Future<void> _ambilFotoKamera() async {
    try {
      final hasil = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 60,
        maxWidth: 1280,
      );
      if (hasil == null) return;

      final dir = await getApplicationDocumentsDirectory();
      final tujuan =
          '${dir.path}/kebutuhan_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final file = await File(hasil.path).copy(tujuan);

      if (await file.length() > _batasFotoBytes) {
        await file.delete();
        if (!mounted) return;
        _pesan('Foto terlalu besar (>1 MB), coba ambil ulang.');
        return;
      }

      if (!mounted) return;
      setState(() {
        _photoPath = file.path;
        _photoUrl = null; // foto baru → perlu diunggah ulang
        _hasPhoto = true;
        _photoError = false;
      });
    } on PlatformException {
      if (!mounted) return;
      _pesan(
        'Kamera tidak dapat dibuka (izin ditolak atau perangkat tidak mendukung kamera).',
      );
    } catch (_) {
      if (!mounted) return;
      _pesan('Gagal mengambil foto dari kamera, coba lagi.');
    }
  }

  void _hapusFoto() {
    setState(() {
      _photoPath = null;
      _photoUrl = null;
      _hasPhoto = false;
      if (_submitted) _photoError = true;
    });
  }

  Future<void> _save() async {
    final hasValidPhoto = _hasPhoto || _photoPath != null;
    setState(() {
      _submitted = true;
      _urgencyError = _urgency == null;
      _photoError = !hasValidPhoto;
    });
    final formValid = _formKey.currentState?.validate() ?? false;
    if (!formValid || _urgency == null || _selectedUnit == null || !hasValidPhoto) {
      return;
    }

    final title = _titleController.text.trim();
    final quantity = int.parse(_quantityController.text.trim());
    final unit = _selectedUnit!;
    final existing = widget.item;
    final online = AppState.instance.isOnline;

    // Jumlah kebutuhan tidak boleh lebih kecil dari bantuan yang sudah diterima.
    if (existing != null) {
      final diterima = PenerimaanRepository.instance
          .totalReceivedForKebutuhan(existing.clientId);
      if (quantity < diterima) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Bantuan $diterima ${existing.unit} sudah diterima. Jumlah tidak boleh kurang dari itu.',
              ),
              backgroundColor: AppColors.danger,
            ),
          );
        return;
      }
    }

    if (existing == null) {
      final location = AuthRepository.instance.currentLocation;
      final poskoName = AuthRepository.instance.currentPoskoName ?? 'Posko Demo';
      _repository.add(
        Item(
          id: _repository.nextId(),
          title: title,
          quantity: quantity,
          unit: unit,
          urgency: _urgency!,
          note: _noteController.text.trim(),
          hasPhoto: _hasPhoto || _photoPath != null,
          photoPath: _photoPath,
          latitude: location.latitude,
          longitude: location.longitude,
          createdAt: DateTime.now(),
          syncStatus: SyncStatus.pending,
          poskoName: poskoName,
        ),
      );
    } else {
      _repository.update(
        existing.copyWith(
          title: title,
          quantity: quantity,
          unit: unit,
          urgency: _urgency,
          note: _noteController.text.trim(),
          hasPhoto: _hasPhoto || _photoPath != null,
          photoPath: _photoPath,
          clearPhotoPath: _photoPath == null,
          photoUrl: _photoUrl,
          clearPhotoUrl: _photoUrl == null,
        ),
      );
    }

    // Notifikasi konfirmasi penyimpanan lokal (FR-10)
    // Notifikasi tidak ditunggu: halaman langsung tertutup setelah simpan.
    unawaited(NotificationService.instance.showNeedSavedNotification(
      itemName: title,
      qtyUnit: '$quantity $unit',
    ));

    if (online) {
      AppState.instance.syncNow();
    } else {
      // Pengingat antrean offline (FR-15)
      unawaited(NotificationService.instance
          .showQueueReminderNotification(_repository.pendingCount));
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            _isEdit
                ? 'Perubahan disimpan'
                : (online
                    ? 'Tersimpan lokal & sedang dikirim ke server'
                    : 'Tersimpan di perangkat · masuk antrean offline'),
          ),
        ),
      );
    Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final item = widget.item!;
    final diterima = PenerimaanRepository.instance
        .totalReceivedForKebutuhan(item.clientId);
    final confirmed = await showPoskoDialog(
      context,
      title: 'Hapus kebutuhan ini?',
      message: diterima > 0
          ? 'Data akan dihapus dan tidak bisa dikembalikan. '
              'Bantuan yang sudah diterima ($diterima ${item.unit}) tetap '
              'tercatat di Penerimaan Bantuan dan stok posko tidak berubah.'
          : 'Data akan dihapus dan tidak bisa dikembalikan.',
      confirmLabel: 'Ya, hapus',
      cancelLabel: 'Batal',
    );
    if (confirmed != true || !mounted) return;
    _repository.remove(item.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Data dihapus')),
      );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PoskoAppBar(
        title: _isEdit ? 'Edit Kebutuhan' : 'Tambah Kebutuhan',
        showBack: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppDimens.screenPadding,
            12,
            AppDimens.screenPadding,
            24,
          ),
          child: Form(
            key: _formKey,
            autovalidateMode: _submitted
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PoskoTextField(
                  controller: _titleController,
                  label: 'Jenis Barang',
                  hintText: 'Contoh: Beras',
                  textInputAction: TextInputAction.next,
                  validator: (value) =>
                      Validators.requiredField(value, fieldName: 'Jenis barang'),
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: PoskoTextField(
                        controller: _quantityController,
                        label: 'Jumlah',
                        hintText: 'Contoh: 100',
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        validator: Validators.quantity,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const PoskoFieldLabel('Satuan'),
                          const SizedBox(height: 8),
                          SatuanField(
                            value: _selectedUnit,
                            onChanged: (value) =>
                                setState(() => _selectedUnit = value),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const PoskoFieldLabel('Tingkat Urgensi'),
                const SizedBox(height: 8),
                _UrgencySelector(
                  selected: _urgency,
                  onChanged: (value) => setState(() {
                    _urgency = value;
                    _urgencyError = false;
                  }),
                ),
                if (_urgencyError)
                  const Padding(
                    padding: EdgeInsets.only(top: 6, left: 4),
                    child: Text(
                      'Pilih tingkat urgensi',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                PoskoTextField(
                  controller: _noteController,
                  label: 'Keterangan',
                  optional: true,
                  hintText: 'Contoh: Dibutuhkan segera',
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                const PoskoFieldLabel('Foto Kondisi Lapangan'),
                const SizedBox(height: 4),
                // FR-09: bukti bahwa kebutuhan ini nyata di lapangan.
                const Text(
                  'Bukti kebutuhan di posko, mis. stok air habis atau pengungsi belum punya selimut.',
                  style: TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                const SizedBox(height: 8),
                _PhotoBox(
                  hasPhoto: _hasPhoto,
                  photoPath: _photoPath,
                  photoUrl: _photoUrl,
                  onTakePhoto: _ambilFotoKamera,
                  onRemovePhoto: _hapusFoto,
                ),
                if (_photoError)
                  const Padding(
                    padding: EdgeInsets.only(top: 6, left: 4),
                    child: Text(
                      'Foto kondisi lapangan wajib diambil',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                PoskoPrimaryButton(
                  label: _isEdit ? 'Simpan Perubahan' : 'Simpan di Perangkat',
                  onPressed: _save,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Koordinat lokasi posko dicatat otomatis. Data tersimpan di database lokal perangkat dan otomatis dikirim saat online.',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.caption,
                ),
                if (_isEdit) ...[
                  const SizedBox(height: 12),
                  PoskoOutlinedButton(
                    label: 'Hapus data ini',
                    isDanger: true,
                    onPressed: _delete,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UrgencySelector extends StatelessWidget {
  const _UrgencySelector({required this.selected, required this.onChanged});
  final Urgency? selected;
  final ValueChanged<Urgency> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final urgency in Urgency.values) ...[
          Expanded(
            child: _UrgencyBox(
              urgency: urgency,
              selected: urgency == selected,
              onTap: () => onChanged(urgency),
            ),
          ),
          if (urgency != Urgency.values.last) const SizedBox(width: 8),
        ],
      ],
    );
  }
}

class _UrgencyBox extends StatelessWidget {
  const _UrgencyBox({
    required this.urgency,
    required this.selected,
    required this.onTap,
  });

  final Urgency urgency;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Urgensi ${urgency.label}',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: AppDimens.urgencyBoxHeight,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.border,
              width: 1,
            ),
          ),
          child: Text(
            urgency.label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: selected ? AppColors.surface : AppColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoBox extends StatelessWidget {
  const _PhotoBox({
    required this.hasPhoto,
    required this.photoPath,
    required this.photoUrl,
    required this.onTakePhoto,
    required this.onRemovePhoto,
  });

  final bool hasPhoto;
  final String? photoPath;
  final String? photoUrl;
  final VoidCallback onTakePhoto;
  final VoidCallback onRemovePhoto;

  @override
  Widget build(BuildContext context) {
    if (photoPath != null || photoUrl != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AppPhoto(
              localPath: photoPath,
              remoteUrl: photoUrl,
              height: 180,
              width: double.infinity,
              fallback: Container(
                height: 120,
                color: AppColors.primaryTint,
                alignment: Alignment.center,
                child: const Text('Foto tersimpan'),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onTakePhoto,
                  icon: const Icon(Icons.photo_camera_outlined, size: 18),
                  label: const Text('Ambil Ulang'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onRemovePhoto,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Hapus Foto'),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Semantics(
      button: true,
      label: 'Ambil foto kondisi lapangan',
      child: InkWell(
        onTap: onTakePhoto,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.primaryTint,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.primary),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                hasPhoto
                    ? Icons.check_circle_outline_rounded
                    : Icons.photo_camera_outlined,
                size: 22,
                color: AppColors.primary,
              ),
              const SizedBox(width: 10),
              Text(
                hasPhoto ? 'Foto Terlampir' : 'Ambil Foto',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
