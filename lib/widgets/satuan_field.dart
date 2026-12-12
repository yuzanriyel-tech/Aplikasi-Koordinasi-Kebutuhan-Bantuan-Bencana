import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'posko_widgets.dart';

/// Pilihan satuan untuk form Tambah Kebutuhan & Catat Bantuan Masuk.
///
/// Dropdown biasa (ringan, tanpa jendela tambahan). Memilih "Lainnya..."
/// memunculkan kolom ketik tepat di bawahnya untuk satuan yang belum ada.
class SatuanField extends StatefulWidget {
  const SatuanField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  static const daftar = [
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

  final String? value;
  final ValueChanged<String> onChanged;

  @override
  State<SatuanField> createState() => _SatuanFieldState();
}

class _SatuanFieldState extends State<SatuanField> {
  static const _lainnya = '__lainnya__';

  final _lainCtrl = TextEditingController();
  String? _pilihan;

  @override
  void initState() {
    super.initState();
    final v = widget.value;
    if (v != null && v.isNotEmpty) {
      if (SatuanField.daftar.contains(v)) {
        _pilihan = v;
      } else {
        _pilihan = _lainnya;
        _lainCtrl.text = v;
      }
    }
  }

  @override
  void dispose() {
    _lainCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lain = _pilihan == _lainnya;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          initialValue: _pilihan,
          isExpanded: true,
          style: AppTextStyles.input,
          decoration: poskoInputDecoration(hintText: 'Pilih satuan'),
          items: [
            for (final s in SatuanField.daftar)
              DropdownMenuItem(value: s, child: Text(s)),
            const DropdownMenuItem(
              value: _lainnya,
              child: Text(
                'Lainnya...',
                style: TextStyle(
                  color: AppColors.primaryDark,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          onChanged: (v) {
            setState(() => _pilihan = v);
            if (v == null) return;
            if (v == _lainnya) {
              widget.onChanged(_lainCtrl.text.trim().toLowerCase());
            } else {
              widget.onChanged(v);
            }
          },
          validator: (v) => v == null ? 'Pilih satuan' : null,
        ),
        if (lain) ...[
          const SizedBox(height: 8),
          TextFormField(
            controller: _lainCtrl,
            autofocus: true,
            maxLength: 20,
            style: AppTextStyles.input,
            decoration: poskoInputDecoration(hintText: 'Ketik satuan')
                .copyWith(counterText: ''),
            onChanged: (t) => widget.onChanged(t.trim().toLowerCase()),
            validator: (t) => (t ?? '').trim().isEmpty ? 'Ketik satuan' : null,
          ),
        ],
      ],
    );
  }
}
