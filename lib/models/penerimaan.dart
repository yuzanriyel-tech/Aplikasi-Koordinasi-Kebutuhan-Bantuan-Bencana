import 'item.dart';

/// Catatan penerimaan bantuan masuk di posko (Modul D — FR-25).
/// Setiap penerimaan akan langsung menambah stok posko yang dihitung di Modul E.
class PenerimaanBantuan {
  final String id;
  final String clientId;

  /// Opsional: `clientId` dari kebutuhan bantuan (Modul A/D) yang terpenuhi.
  /// Null jika bantuan masuk berasal dari donasi langsung / tambahan tanpa permintaan sebelumnya.
  final String? kebutuhanClientId;
  final String jenisBarang;
  final int jumlahDiterima;
  final String satuan;
  final String catatan;
  final DateTime receivedAt;
  final DateTime updatedAt;
  final SyncStatus syncStatus;

  PenerimaanBantuan({
    String? id,
    String? clientId,
    this.kebutuhanClientId,
    required this.jenisBarang,
    required this.jumlahDiterima,
    required this.satuan,
    this.catatan = '',
    required this.receivedAt,
    DateTime? updatedAt,
    this.syncStatus = SyncStatus.pending,
  })  : id = id ?? receivedAt.microsecondsSinceEpoch.toString(),
        clientId = clientId ?? 'recv-${id ?? receivedAt.microsecondsSinceEpoch}',
        updatedAt = updatedAt ?? receivedAt;

  PenerimaanBantuan copyWith({
    String? jenisBarang,
    int? jumlahDiterima,
    String? satuan,
    String? catatan,
    DateTime? updatedAt,
    SyncStatus? syncStatus,
  }) {
    return PenerimaanBantuan(
      id: id,
      clientId: clientId,
      kebutuhanClientId: kebutuhanClientId,
      jenisBarang: jenisBarang ?? this.jenisBarang,
      jumlahDiterima: jumlahDiterima ?? this.jumlahDiterima,
      satuan: satuan ?? this.satuan,
      catatan: catatan ?? this.catatan,
      receivedAt: receivedAt,
      updatedAt: updatedAt ?? DateTime.now(),
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'client_id': clientId,
        'kebutuhan_client_id': kebutuhanClientId,
        'jenis_barang': jenisBarang,
        'jumlah_diterima': jumlahDiterima,
        'satuan': satuan,
        'catatan': catatan,
        'received_at': receivedAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
        'sync_status': syncStatus.name,
      };

  factory PenerimaanBantuan.fromMap(Map<String, Object?> map) {
    final receivedMs = (map['received_at'] as int?) ?? 0;
    final updatedMs = (map['updated_at'] as int?) ?? receivedMs;
    return PenerimaanBantuan(
      id: map['id'] as String,
      clientId: (map['client_id'] as String?) ?? 'recv-${map['id']}',
      kebutuhanClientId: map['kebutuhan_client_id'] as String?,
      jenisBarang: map['jenis_barang'] as String,
      jumlahDiterima: (map['jumlah_diterima'] as num).toInt(),
      satuan: map['satuan'] as String,
      catatan: (map['catatan'] as String?) ?? '',
      receivedAt: DateTime.fromMillisecondsSinceEpoch(receivedMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs),
      syncStatus: SyncStatus.fromName(map['sync_status'] as String?),
    );
  }

  /// Membentuk [PenerimaanBantuan] dari baris respons `GET /api/sync`.
  factory PenerimaanBantuan.fromServerMap(Map<String, dynamic> map,
      {PenerimaanBantuan? local}) {
    final receivedMs = (map['received_at'] as num?)?.toInt() ?? 0;
    final updatedMs = (map['updated_at'] as num?)?.toInt() ?? receivedMs;
    final clientId = map['client_id'].toString();
    return PenerimaanBantuan(
      id: local?.id ?? (map['id'] ?? clientId).toString(),
      clientId: clientId,
      kebutuhanClientId: map['kebutuhan_client_id'] as String?,
      jenisBarang: map['jenis_barang'] as String,
      jumlahDiterima: (map['jumlah_diterima'] as num).toInt(),
      satuan: (map['satuan'] as String?) ?? 'unit',
      catatan: (map['catatan'] as String?) ?? '',
      receivedAt: DateTime.fromMillisecondsSinceEpoch(receivedMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs),
      syncStatus: SyncStatus.sent,
    );
  }
}
