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

  /// URL foto serah terima di server (`/uploads/...`).
  final String? fotoUrl;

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
    this.fotoUrl,
  })  : id = id ?? tanggal.microsecondsSinceEpoch.toString(),
        clientId = clientId ?? 'dist-${id ?? tanggal.microsecondsSinceEpoch}',
        updatedAt = updatedAt ?? tanggal;

  bool get adaFotoLokal => fotoPath != null && fotoPath!.isNotEmpty;

  bool get adaFotoServer => fotoUrl != null && fotoUrl!.isNotEmpty;

  bool get adaFoto => adaFotoLokal || adaFotoServer;

  /// Foto lokal yang belum pernah diunggah ke server.
  bool get perluUnggahFoto => adaFotoLokal && !adaFotoServer;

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
    String? fotoUrl,
    bool clearFotoUrl = false,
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
      fotoUrl: clearFotoUrl ? null : (fotoUrl ?? this.fotoUrl),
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
        'foto_url': fotoUrl,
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
      fotoUrl: map['foto_url'] as String?,
      tanggal: DateTime.fromMillisecondsSinceEpoch(tanggalMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs),
      syncStatus: SyncStatus.fromName(map['sync_status'] as String?),
    );
  }

  /// Membentuk [Penyaluran] dari baris respons `GET /api/sync` (kolom server).
  /// `foto_path` milik server diabaikan; path lokal HP ini dipertahankan dari [local].
  factory Penyaluran.fromServerMap(Map<String, dynamic> map, {Penyaluran? local}) {
    final tanggalMs = (map['tanggal'] as num?)?.toInt() ?? 0;
    final updatedMs = (map['updated_at'] as num?)?.toInt() ?? tanggalMs;
    final serverUrl = map['foto_url'] as String?;
    final clientId = map['client_id'].toString();
    return Penyaluran(
      id: local?.id ?? (map['id'] ?? clientId).toString(),
      clientId: clientId,
      namaPenerima: (map['nama_penerima'] as String?) ?? '',
      jenisBarang: map['jenis_barang'] as String,
      jumlah: (map['jumlah'] as num).toInt(),
      satuan: (map['satuan'] as String?) ?? 'unit',
      fotoPath: local?.fotoPath,
      fotoUrl:
          (serverUrl != null && serverUrl.isNotEmpty) ? serverUrl : local?.fotoUrl,
      tanggal: DateTime.fromMillisecondsSinceEpoch(tanggalMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs),
      syncStatus: SyncStatus.sent,
    );
  }
}
