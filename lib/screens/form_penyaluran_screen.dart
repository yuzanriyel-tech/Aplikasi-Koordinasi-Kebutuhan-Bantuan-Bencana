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
import '../widgets/app_toast.dart';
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

  String? _jenisBarang;
  String? _satuan;
  String? _fotoPath;
  String? _fotoUrl;
  bool _simulasiFoto = false;
  bool _isLoading = false;
  bool _submitted = false;
  bool _fotoError = false;

  bool get _modeEdit => widget.awal != null;
  bool get _adaFoto =>
      _fotoPath != null || _fotoUrl != null || _simulasiFoto;

  /// Daftar nama jenis barang unik dari stok posko (tanpa duplikat nama
  /// meskipun satu barang punya beberapa satuan, mis. Air Mineral botol & dus).
  List<String> get _daftarJenisBarang {
    final seen = <String>{};
    final result = <String>[];
    for (final b in widget.stok) {
      final nama = b.nama.trim();
      final key = nama.toLowerCase();
      if (nama.isNotEmpty && seen.add(key)) {
        result.add(nama);
      }
    }
    if (_jenisBarang != null &&
        _jenisBarang!.trim().isNotEmpty &&
        seen.add(_jenisBarang!.trim().toLowerCase())) {
      result.insert(0, _jenisBarang!.trim());
    }
    return result;
  }

  /// Daftar satuan yang tersedia di stok untuk `_jenisBarang` yang dipilih.
  List<String> get _satuanTersediaUntukBarang {
    if (_jenisBarang == null) return const [];
    final key = _jenisBarang!.trim().toLowerCase();
    final seen = <String>{};
    final result = <String>[];
    for (final b in widget.stok) {
      if (b.nama.trim().toLowerCase() == key) {
        final s = b.satuan.trim();
        if (s.isNotEmpty && seen.add(s.toLowerCase())) {
          result.add(s);
        }
      }
    }
    return result;
  }

  /// Opsi dropdown Satuan: hanya satuan yang benar-benar ada di stok masuk.
  /// - Jika Jenis Barang belum dipilih: seluruh satuan unik dari stok posko.
  /// - Jika Jenis Barang sudah dipilih: khusus satuan milik barang tersebut.
  List<String> get _opsiSatuan {
    final seen = <String>{};
    final list = <String>[];
    void tambah(String s) {
      final trimmed = s.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed.toLowerCase())) {
        list.add(trimmed);
      }
    }

    if (_jenisBarang != null) {
      for (final s in _satuanTersediaUntukBarang) {
        tambah(s);
      }
    } else {
      for (final b in widget.stok) {
        tambah(b.satuan);
      }
    }
    if (_satuan != null) {
      tambah(_satuan!);
    }
    return list;
  }

  /// Stok yang cocok dengan pasangan `(_jenisBarang, _satuan)`.
  StokBarang? get _stokTerpilih {
    if (_jenisBarang == null || _satuan == null) return null;
    final namaKey = _jenisBarang!.trim().toLowerCase();
    final satuanKey = _satuan!.trim().toLowerCase();
    for (final b in widget.stok) {
      if (b.nama.trim().toLowerCase() == namaKey &&
          b.satuan.trim().toLowerCase() == satuanKey) {
        return b;
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final a = widget.awal;
    if (a != null && widget.stok.isNotEmpty) {
      _namaCtrl.text = a.namaPenerima;
      _jumlahCtrl.text = a.jumlah.toString();
      final matched = widget.stok.where(
        (b) => b.nama.trim().toLowerCase() == a.jenisBarang.trim().toLowerCase(),
      );
      _jenisBarang =
          matched.isNotEmpty ? matched.first.nama : a.jenisBarang.trim();
      final matchedUnit = _opsiSatuan.where(
        (s) => s.toLowerCase() == a.satuan.trim().toLowerCase(),
      );
      _satuan = matchedUnit.isNotEmpty ? matchedUnit.first : a.satuan.trim();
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
    if (a != null &&
        a.jenisBarang.trim().toLowerCase() == b.nama.trim().toLowerCase() &&
        a.satuan.trim().toLowerCase() == b.satuan.trim().toLowerCase()) {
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

  String? _validasiSatuan(String? v) {
    if (v == null || v.trim().isEmpty) return 'Pilih satuan';
    if (_jenisBarang != null) {
      final tersedia = _satuanTersediaUntukBarang;
      final cocok = tersedia.any(
        (s) => s.toLowerCase() == v.trim().toLowerCase(),
      );
      if (tersedia.isNotEmpty && !cocok) {
        return 'Stok tersedia dalam satuan ${tersedia.join(', ')}';
      }
    }
    return null;
  }

  String? _validasiJumlah(String? v) {
    final angka = int.tryParse((v ?? '').trim());
    if (angka == null || angka <= 0) {
      return 'Jumlah harus berupa angka lebih dari 0';
    }
    final stok = _stokTerpilih;
    if (stok != null && angka > _tersedia(stok)) {
      return 'Melebihi sisa stok';
    }
    return null;
  }

  void _pesan(String teks) {
    AppToast.show(context, teks, isError: true);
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
      final stok = _stokTerpilih;
      if (stok != null && angka != null && angka > _tersedia(stok)) {
        // FR-31: notifikasi lokal peringatan kritis jika melebihi sisa stok
        await NotificationService.instance.showCriticalStockAlert(
          itemName: stok.nama,
          requested: angka,
          remaining: _tersedia(stok),
          unit: stok.satuan,
        );
      }
      return;
    }
    if (!_adaFoto) return;

    setState(() => _isLoading = true);
    await Future.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;

    final stok = _stokTerpilih;
    final hasil = Penyaluran(
      namaPenerima: _namaCtrl.text.trim(),
      jenisBarang: stok?.nama ?? _jenisBarang!,
      jumlah: int.parse(_jumlahCtrl.text.trim()),
      satuan: stok?.satuan ?? _satuan!,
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
    final jenisItems = _daftarJenisBarang;
    final satuanItems = _opsiSatuan;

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
              DropdownButtonFormField<String>(
                initialValue: _jenisBarang,
                isExpanded: true,
                style: AppTextStyles.input,
                decoration: poskoInputDecoration(
                  hintText: 'Pilih jenis barang',
                ),
                items: jenisItems
                    .map((nama) =>
                        DropdownMenuItem(value: nama, child: Text(nama)))
                    .toList(),
                onChanged: (v) {
                  setState(() {
                    _jenisBarang = v;
                    if (_satuan != null) {
                      final cocok = _satuanTersediaUntukBarang.where(
                        (s) => s.toLowerCase() == _satuan!.trim().toLowerCase(),
                      );
                      _satuan = cocok.isNotEmpty ? cocok.first : null;
                    }
                  });
                  if (_submitted) _formKey.currentState?.validate();
                },
                validator: (v) => v == null ? 'Pilih jenis barang' : null,
              ),
              const SizedBox(height: 16),
              const PoskoFieldLabel('Satuan'),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('$_jenisBarang|$_satuan'),
                initialValue: _satuan,
                isExpanded: true,
                style: AppTextStyles.input,
                decoration: poskoInputDecoration(
                  hintText: 'Pilih satuan',
                ),
                items: satuanItems
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) {
                  setState(() => _satuan = v);
                  if (_submitted) _formKey.currentState?.validate();
                },
                validator: _validasiSatuan,
              ),
              const SizedBox(height: 16),
              const PoskoFieldLabel('Jumlah'),
              const SizedBox(height: 8),
              TextFormField(
                controller: _jumlahCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: AppTextStyles.input,
                decoration: poskoInputDecoration(hintText: 'Contoh: 5'),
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
