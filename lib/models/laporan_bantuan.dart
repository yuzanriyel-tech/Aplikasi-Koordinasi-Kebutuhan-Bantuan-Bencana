import 'item.dart';

class LaporanBantuan {
  final String id;
  final String clientId;
  final String namaKebutuhan;
  final String jumlah;
  final int quantityInt;
  final String unit;
  final String prioritas;
  final String keterangan;
  final double? latitude;
  final double? longitude;
  final DateTime tanggalDibuat;
  final DateTime terakhirDiperbarui;
  final String dibuatOleh;

  const LaporanBantuan({
    required this.id,
    this.clientId = '',
    required this.namaKebutuhan,
    required this.jumlah,
    this.quantityInt = 0,
    this.unit = 'unit',
    required this.prioritas,
    required this.keterangan,
    required this.latitude,
    required this.longitude,
    required this.tanggalDibuat,
    required this.terakhirDiperbarui,
    required this.dibuatOleh,
  });

  factory LaporanBantuan.fromItem(Item item) {
    return LaporanBantuan(
      id: item.id,
      clientId: item.clientId,
      namaKebutuhan: item.title,
      jumlah: item.subtitle,
      quantityInt: item.quantity,
      unit: item.unit,
      prioritas: item.urgency.label,
      // Nilai asli (boleh kosong). Teks "Belum ada keterangan" hanya
      // tampilan, jangan sampai ikut tersimpan saat laporan diedit.
      keterangan: item.note.trim() == 'Belum ada keterangan tambahan.'
          ? ''
          : item.note.trim(),
      latitude: item.latitude,
      longitude: item.longitude,
      tanggalDibuat: item.createdAt,
      terakhirDiperbarui: item.updatedAt,
      dibuatOleh: item.poskoName,
    );
  }

  LaporanBantuan copyWith({
    String? keterangan,
    double? latitude,
    double? longitude,
    DateTime? terakhirDiperbarui,
  }) {
    return LaporanBantuan(
      id: id,
      clientId: clientId,
      namaKebutuhan: namaKebutuhan,
      jumlah: jumlah,
      quantityInt: quantityInt,
      unit: unit,
      prioritas: prioritas,
      keterangan: keterangan ?? this.keterangan,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      tanggalDibuat: tanggalDibuat,
      terakhirDiperbarui: terakhirDiperbarui ?? this.terakhirDiperbarui,
      dibuatOleh: dibuatOleh,
    );
  }
}
