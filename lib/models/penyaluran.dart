import 'item.dart';

class Penyaluran {
  final String id;
  final String clientId;
  final String namaPenerima;
  final String jenisBarang;
  final int jumlah;
  final String satuan;
  final DateTime tanggal;
  final DateTime updatedAt;
  final SyncStatus syncStatus;

  /// Path file foto serah terima (null = tidak ada foto).
  final String? fotoPath;

  Penyaluran({
    String? id,
    String? clientId,
    required this.namaPenerima,
    required this.jenisBarang,
    required this.jumlah,
    required this.satuan,
    required this.tanggal,
    DateTime? updatedAt,
    this.syncStatus = SyncStatus.pending,
    this.fotoPath,
  })  : id = id ?? tanggal.microsecondsSinceEpoch.toString(),
        clientId = clientId ?? 'dist-${id ?? tanggal.microsecondsSinceEpoch}',
        updatedAt = updatedAt ?? tanggal;

  bool get adaFoto => fotoPath != null && fotoPath!.isNotEmpty;

  Penyaluran copyWith({
    String? namaPenerima,
    String? jenisBarang,
    int? jumlah,
    String? satuan,
    DateTime? tanggal,
    DateTime? updatedAt,
    SyncStatus? syncStatus,
    String? fotoPath,
    bool clearFotoPath = false,
  }) {
    return Penyaluran(
      id: id,
      clientId: clientId,
      namaPenerima: namaPenerima ?? this.namaPenerima,
      jenisBarang: jenisBarang ?? this.jenisBarang,
      jumlah: jumlah ?? this.jumlah,
      satuan: satuan ?? this.satuan,
      tanggal: tanggal ?? this.tanggal,
      updatedAt: updatedAt ?? DateTime.now(),
      syncStatus: syncStatus ?? this.syncStatus,
      fotoPath: clearFotoPath ? null : (fotoPath ?? this.fotoPath),
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'client_id': clientId,
        'nama_penerima': namaPenerima,
        'jenis_barang': jenisBarang,
        'jumlah': jumlah,
        'satuan': satuan,
        'foto_path': fotoPath,
        'tanggal': tanggal.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
        'sync_status': syncStatus.name,
      };

  factory Penyaluran.fromMap(Map<String, Object?> map) {
    final tanggalMs = (map['tanggal'] as int?) ?? 0;
    final updatedMs = (map['updated_at'] as int?) ?? tanggalMs;
    return Penyaluran(
      id: map['id'] as String,
      clientId: (map['client_id'] as String?) ?? 'dist-${map['id']}',
      namaPenerima: map['nama_penerima'] as String,
      jenisBarang: map['jenis_barang'] as String,
      jumlah: (map['jumlah'] as num).toInt(),
      satuan: map['satuan'] as String,
      fotoPath: map['foto_path'] as String?,
      tanggal: DateTime.fromMillisecondsSinceEpoch(tanggalMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs),
      syncStatus: SyncStatus.fromName(map['sync_status'] as String?),
    );
  }
}
