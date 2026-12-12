import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../models/penyaluran.dart';
import '../models/stok_barang.dart';
import '../services/notification_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_photo.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_widgets.dart';

class FormPenyaluranScreen extends StatefulWidget {
  final List<StokBarang> stok;
  final Penyaluran? awal;

  const FormPenyaluranScreen({super.key, required this.stok, this.awal});

  @override
  State<FormPenyaluranScreen> createState() => _FormPenyaluranScreenState();
}

class _FormPenyaluranScreenState extends State<FormPenyaluranScreen> {
  static const _batasFotoBytes = 1024 * 1024; // NFR-13: maksimal 1 MB

  final _formKey = GlobalKey<FormState>();
  final _namaCtrl = TextEditingController();
  final _jumlahCtrl = TextEditingController();
  final _picker = ImagePicker();

  StokBarang? _barang;
  String? _fotoPath;
  String? _fotoUrl;
  bool _simulasiFoto = false;
  bool _isLoading = false;
  bool _submitted = false;
  bool _fotoError = false;

  bool get _modeEdit => widget.awal != null;
  bool get _adaFoto =>
      _fotoPath != null || _fotoUrl != null || _simulasiFoto;

  @override
  void initState() {
    super.initState();
    final a = widget.awal;
    if (a != null && widget.stok.isNotEmpty) {
      _namaCtrl.text = a.namaPenerima;
      _jumlahCtrl.text = a.jumlah.toString();
      _barang = widget.stok.firstWhere(
        (b) => b.nama.toLowerCase() == a.jenisBarang.toLowerCase(),
        orElse: () => widget.stok.first,
      );
      _fotoPath = a.fotoPath;
      _fotoUrl = a.fotoUrl;
    }
  }

  @override
  void dispose() {
    _namaCtrl.dispose();
    _jumlahCtrl.dispose();
    super.dispose();
  }

  int _tersedia(StokBarang b) {
    final a = widget.awal;
    if (a != null && a.jenisBarang.toLowerCase() == b.nama.toLowerCase()) {
      return b.sisa + a.jumlah;
    }
    return b.sisa;
  }

  String? _validasiNama(String? v) {
    if (v == null || v.trim().isEmpty) {
      return 'Nama penerima tidak boleh kosong';
    }
    return null;
  }

  String? _validasiJumlah(String? v) {
    final angka = int.tryParse((v ?? '').trim());
    if (angka == null || angka <= 0) {
      return 'Jumlah harus berupa angka lebih dari 0';
    }
    if (_barang != null && angka > _tersedia(_barang!)) {
      // Saat error, teks bantuan "Sisa stok" tertutup, jadi angkanya
      // disebut langsung di pesan error.
      return 'Melebihi sisa stok (sisa ${_tersedia(_barang!)} ${_barang!.satuan})';
    }
    return null;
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

  Future<void> _ambilFoto() async {
    try {
      final hasil = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 60,
        maxWidth: 1280,
      );
      if (hasil == null) return;

      final dir = await getApplicationDocumentsDirectory();
      final tujuan =
          '${dir.path}/serah_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final file = await File(hasil.path).copy(tujuan);

      if (await file.length() > _batasFotoBytes) {
        await file.delete();
        if (!mounted) return;
        _pesan('Foto terlalu besar (>1 MB), coba ambil ulang');
        return;
      }

      if (!mounted) return;
      setState(() {
        _fotoPath = file.path;
        _fotoUrl = null; // foto baru → perlu diunggah ulang
        _fotoError = !_adaFoto;
      });
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _simulasiFoto = !_simulasiFoto;
        _fotoError = !_adaFoto;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _simulasiFoto = !_simulasiFoto;
        _fotoError = !_adaFoto;
      });
    }
  }

  Future<void> _simpan() async {
    setState(() {
      _submitted = true;
      _fotoError = !_adaFoto;
    });
    final formValid = _formKey.currentState!.validate();
    if (!formValid) {
      final angka = int.tryParse(_jumlahCtrl.text.trim());
      if (_barang != null && angka != null && angka > _tersedia(_barang!)) {
        // FR-31: notifikasi lokal peringatan kritis jika melebihi sisa stok
        await NotificationService.instance.showCriticalStockAlert(
          itemName: _barang!.nama,
          requested: angka,
          remaining: _tersedia(_barang!),
          unit: _barang!.satuan,
        );
      }
      return;
    }
    if (!_adaFoto) return;

    setState(() => _isLoading = true);
    await Future.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;

    final hasil = Penyaluran(
      namaPenerima: _namaCtrl.text.trim(),
      jenisBarang: _barang!.nama,
      jumlah: int.parse(_jumlahCtrl.text.trim()),
      // Satuan selalu mengikuti stok barang (tidak bisa dipilih bebas).
      satuan: _barang!.satuan,
      tanggal: widget.awal?.tanggal ?? DateTime.now(),
      fotoPath: _fotoPath,
      fotoUrl: _fotoUrl,
    );

    Navigator.pop(context, hasil);
  }

  Widget _areaFoto() {
    final hasPhoto = _adaFoto;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: _ambilFoto,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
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
                  color: AppColors.primary,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Text(
                  hasPhoto ? 'Foto Terlampir' : 'Ambil Foto Bukti',
                  style: const TextStyle(
                    color: AppColors.primaryDark,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_fotoPath != null || _fotoUrl != null) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AppPhoto(
              localPath: _fotoPath,
              remoteUrl: _fotoUrl,
              height: 170,
              width: double.infinity,
              fallback: const SizedBox.shrink(),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PoskoAppBar(
        title: _modeEdit ? 'Edit Penyaluran' : 'Catat Penyaluran',
        showBack: true,
      ),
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
              PoskoTextField(
                controller: _namaCtrl,
                label: 'Nama Penerima Warga',
                hintText: 'Contoh: Siti Aminah',
                validator: _validasiNama,
              ),
              const SizedBox(height: 16),
              const PoskoFieldLabel('Jenis Barang'),
              const SizedBox(height: 8),
              DropdownButtonFormField<StokBarang>(
                initialValue: _barang,
                isExpanded: true,
                style: AppTextStyles.input,
                decoration: poskoInputDecoration(
                  hintText: 'Pilih jenis barang',
                ),
                // Di daftar: nama + sisa stok. Setelah dipilih: nama saja.
                selectedItemBuilder: (context) => widget.stok
                    .map((b) => Align(
                          alignment: Alignment.centerLeft,
                          child: Text(b.nama),
                        ))
                    .toList(),
                items: widget.stok
                    .map((b) => DropdownMenuItem(
                          value: b,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  b.nama,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                'sisa ${_tersedia(b)} ${b.satuan}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ))
                    .toList(),
                onChanged: (v) {
                  setState(() => _barang = v);
                  if (_submitted) _formKey.currentState?.validate();
                },
                validator: (v) => v == null ? 'Pilih jenis barang' : null,
              ),
              const SizedBox(height: 16),
              const PoskoFieldLabel('Jumlah'),
              const SizedBox(height: 8),
              TextFormField(
                controller: _jumlahCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: AppTextStyles.input,
                // Satuan otomatis dari stok barang yang dipilih.
                decoration: poskoInputDecoration(hintText: 'Contoh: 5').copyWith(
                  suffixText: _barang?.satuan,
                  helperText: _barang == null
                      ? 'Pilih jenis barang dulu'
                      : 'Sisa stok: ${_tersedia(_barang!)} ${_barang!.satuan}',
                ),
                validator: _validasiJumlah,
              ),
              const SizedBox(height: 16),
              const PoskoFieldLabel('Foto Bukti Serah Terima'),
              const SizedBox(height: 8),
              _areaFoto(),
              if (_fotoError)
                const Padding(
                  padding: EdgeInsets.only(top: 6, left: 4),
                  child: Text(
                    'Foto bukti serah terima wajib diambil',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              PoskoPrimaryButton(
                label: _modeEdit ? 'Simpan Perubahan' : 'Simpan Penyaluran',
                onPressed: _isLoading ? null : _simpan,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
