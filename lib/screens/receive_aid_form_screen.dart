import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/penerimaan_repository.dart';
import '../models/item.dart';
import '../models/laporan_bantuan.dart';
import '../models/penerimaan.dart';
import '../services/notification_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../utils/validators.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_widgets.dart';
import '../widgets/satuan_field.dart';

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

  final _formKey = GlobalKey<FormState>();
  final _jenisCtrl = TextEditingController();
  final _jumlahCtrl = TextEditingController();
  final _catatanCtrl = TextEditingController();

  String? _satuan;

  // Ditentukan sekali saat halaman dibuka: satuan dari laporan dikunci.
  bool _dariLaporan = false;
  bool _saving = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    final report = widget.fromReport;
    if (report != null) {
      _jenisCtrl.text = report.namaKebutuhan;
      // Isi otomatis dengan SISA yang belum diterima (bukan jumlah penuh),
      // agar penerimaan bertahap tidak tercatat dobel.
      final sudahDiterima = PenerimaanRepository.instance
          .totalReceivedForKebutuhan(report.clientId);
      final sisa = report.quantityInt - sudahDiterima;
      if (sisa > 0) {
        _jumlahCtrl.text = '$sisa';
      }
      _satuan = report.unit.isNotEmpty ? report.unit : null;
      _dariLaporan = _satuan != null;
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
      // Selalu `pending` dulu: status "Terkirim" hanya setelah server
      // mengonfirmasi (aturan PRD). Saat online, AppState langsung mengirimnya.
      syncStatus: SyncStatus.pending,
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
                          // Dari laporan: satuan mengikuti laporan (terkunci)
                          // agar stok tidak tercampur satuan berbeda.
                          if (_dariLaporan)
                            InputDecorator(
                              decoration: poskoInputDecoration(),
                              child: Text(
                                _satuan ?? '-',
                                style: AppTextStyles.input,
                              ),
                            )
                          else
                            SatuanField(
                              value: _satuan,
                              onChanged: (v) => setState(() => _satuan = v),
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
