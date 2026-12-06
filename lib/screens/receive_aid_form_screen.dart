import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/penerimaan_repository.dart';
import '../models/item.dart';
import '../models/laporan_bantuan.dart';
import '../models/penerimaan.dart';
import '../services/notification_service.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../utils/validators.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_widgets.dart';

/// Form Pencatatan Penerimaan Bantuan Masuk (Modul D — FR-25 & FR-26).
/// Mendukung dua jalur:
/// 1. Konfirmasi bantuan dari laporan kebutuhan yang sudah terkirim (jumlah dapat disesuaikan).
/// 2. Pencatatan bantuan masuk tambahan/donasi langsung tanpa permintaan sebelumnya.
/// Setiap simpan langsung menambah Rekap Stok Posko (Modul E).
class ReceiveAidFormScreen extends StatefulWidget {
  const ReceiveAidFormScreen({super.key, this.fromReport});

  final LaporanBantuan? fromReport;

  @override
  State<ReceiveAidFormScreen> createState() => _ReceiveAidFormScreenState();
}

class _ReceiveAidFormScreenState extends State<ReceiveAidFormScreen> {
  static const _daftarSatuan = [
    'kg',
    'dus',
    'botol',
    'lembar',
    'paket',
    'unit',
    'buah',
    'pak',
    'liter',
    'kotak',
    'helai',
  ];

  final _formKey = GlobalKey<FormState>();
  final _jenisCtrl = TextEditingController();
  final _jumlahCtrl = TextEditingController();
  final _catatanCtrl = TextEditingController();

  String? _satuan;
  bool _saving = false;
  bool _submitted = false;

  List<String> get _opsiSatuan {
    final list = List<String>.of(_daftarSatuan);
    if (_satuan != null && _satuan!.isNotEmpty && !list.contains(_satuan)) {
      list.insert(0, _satuan!);
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    final report = widget.fromReport;
    if (report != null) {
      _jenisCtrl.text = report.namaKebutuhan;
      if (report.quantityInt > 0) {
        _jumlahCtrl.text = '${report.quantityInt}';
      }
      _satuan = report.unit.isNotEmpty ? report.unit : null;
    }
  }

  @override
  void dispose() {
    _jenisCtrl.dispose();
    _jumlahCtrl.dispose();
    _catatanCtrl.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    setState(() => _submitted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_satuan == null) return;

    setState(() => _saving = true);

    final jenis = _jenisCtrl.text.trim();
    final jumlah = int.parse(_jumlahCtrl.text.trim());
    final satuan = _satuan!;
    final catatan = _catatanCtrl.text.trim();
    final now = DateTime.now();

    final entry = PenerimaanBantuan(
      kebutuhanClientId: widget.fromReport?.clientId.isNotEmpty == true
          ? widget.fromReport!.clientId
          : null,
      jenisBarang: jenis,
      jumlahDiterima: jumlah,
      satuan: satuan,
      catatan: catatan,
      receivedAt: now,
      syncStatus: AppState.instance.isOnline
          ? SyncStatus.sent
          : SyncStatus.pending,
    );

    PenerimaanRepository.instance.add(entry);

    await NotificationService.instance.showReportOrReceiveNotification(
      title: 'Bantuan Diterima Dicatat',
      body:
          '$jenis ($jumlah $satuan) telah masuk dan otomatis menambah Rekap Stok Posko.',
    );

    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.pop(context, entry);
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.fromReport;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: PoskoAppBar(
        title: report != null ? 'Konfirmasi Terima Bantuan' : 'Terima Bantuan',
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
                PoskoBanner(
                  icon: Icons.inventory_rounded,
                  title: report != null
                      ? 'Dari laporan: ${report.namaKebutuhan} (${report.jumlah})'
                      : 'Catat bantuan masuk ke posko',
                  subtitle: report != null
                      ? 'Sesuaikan jumlah jika barang yang diterima berbeda dari permintaan. Stok posko akan bertambah otomatis.'
                      : 'Gunakan form ini untuk bantuan tambahan/donasi langsung. Stok posko akan bertambah otomatis.',
                  tinted: true,
                ),
                const SizedBox(height: 18),
                PoskoTextField(
                  controller: _jenisCtrl,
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const PoskoFieldLabel('Jumlah Diterima'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _jumlahCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            style: AppTextStyles.input,
                            decoration: poskoInputDecoration(
                              hintText: 'Contoh: 50',
                            ),
                            validator: Validators.quantity,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const PoskoFieldLabel('Satuan'),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: _satuan,
                            isExpanded: true,
                            style: AppTextStyles.input,
                            decoration: poskoInputDecoration(
                              hintText: 'Pilih satuan',
                            ),
                            items: _opsiSatuan
                                .map((s) => DropdownMenuItem(
                                      value: s,
                                      child: Text(s),
                                    ))
                                .toList(),
                            onChanged: (v) => setState(() => _satuan = v),
                            validator: (v) =>
                                v == null || v.isEmpty ? 'Pilih satuan' : null,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                PoskoTextField(
                  controller: _catatanCtrl,
                  label: 'Catatan Penerimaan',
                  optional: true,
                  hintText: 'Contoh: Diterima dari relawan BPBD tahap 2',
                  maxLines: 2,
                ),
                const SizedBox(height: 24),
                PoskoPrimaryButton(
                  label: _saving ? 'Menyimpan...' : 'Simpan Penerimaan',
                  onPressed: _saving ? null : _simpan,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
