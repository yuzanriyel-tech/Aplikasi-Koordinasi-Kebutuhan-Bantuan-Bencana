/// Tingkat urgensi kebutuhan bantuan.
enum Urgency {
  rendah('Rendah', 1),
  sedang('Sedang', 2),
  tinggi('Tinggi', 3);

  const Urgency(this.label, this.priorityRank);
  final String label;

  /// Semakin besar semakin tinggi prioritasnya (Tinggi=3, Sedang=2, Rendah=1).
  final int priorityRank;

  static Urgency fromName(String? value) {
    switch (value?.toLowerCase()) {
      case 'tinggi':
        return Urgency.tinggi;
      case 'sedang':
        return Urgency.sedang;
      default:
        return Urgency.rendah;
    }
  }
}

/// Status sinkronisasi sebuah data ke server.
enum SyncStatus {
  pending('Menunggu'),
  sent('Terkirim'),
  failed('Gagal');

  const SyncStatus(this.label);
  final String label;

  static SyncStatus fromName(String? value) {
    switch (value?.toLowerCase()) {
      case 'sent':
      case 'terkirim':
        return SyncStatus.sent;
      case 'failed':
      case 'gagal':
        return SyncStatus.failed;
      default:
        return SyncStatus.pending;
    }
  }
}

class Item {
  final String id;

  /// Identitas unik klien untuk mencegah duplikasi data saat sinkronisasi ulang.
  final String clientId;
  final String title; // jenis barang
  final int quantity;
  final String unit;
  final Urgency urgency;
  final String note;
  final bool hasPhoto;
  final String? photoPath;

  /// URL foto di server (`/uploads/...`) setelah berhasil diunggah atau ditarik dari server.
  final String? photoUrl;
  final double latitude;
  final double longitude;
  final DateTime createdAt;
  final DateTime updatedAt;
  final SyncStatus syncStatus;
  final String poskoName;

  Item({
    required this.id,
    String? clientId,
    required this.title,
    required this.quantity,
    required this.unit,
    required this.urgency,
    required this.createdAt,
    DateTime? updatedAt,
    this.note = '',
    this.hasPhoto = false,
    this.photoPath,
    this.photoUrl,
    this.latitude = -6.9715,
    this.longitude = 107.6191,
    this.syncStatus = SyncStatus.pending,
    this.poskoName = 'Posko Demo',
  })  : clientId = clientId ?? 'need-$id',
        updatedAt = updatedAt ?? createdAt;

  String get subtitle => '$quantity $unit';

  String get description =>
      note.trim().isEmpty ? 'Tidak ada keterangan tambahan.' : note;

  bool get isPending => syncStatus == SyncStatus.pending;

  bool get hasLocalPhoto => photoPath != null && photoPath!.isNotEmpty;

  bool get hasRemotePhoto => photoUrl != null && photoUrl!.isNotEmpty;

  bool get hasAnyPhoto => hasLocalPhoto || hasRemotePhoto;

  /// Foto lokal yang belum pernah diunggah ke server.
  bool get needsPhotoUpload => hasLocalPhoto && !hasRemotePhoto;

  bool get needsSync =>
      syncStatus == SyncStatus.pending || syncStatus == SyncStatus.failed;

  Item copyWith({
    String? clientId,
    String? title,
    int? quantity,
    String? unit,
    Urgency? urgency,
    String? note,
    bool? hasPhoto,
    String? photoPath,
    bool clearPhotoPath = false,
    String? photoUrl,
    bool clearPhotoUrl = false,
    double? latitude,
    double? longitude,
    DateTime? updatedAt,
    SyncStatus? syncStatus,
    String? poskoName,
  }) {
    return Item(
      id: id,
      clientId: clientId ?? this.clientId,
      title: title ?? this.title,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      urgency: urgency ?? this.urgency,
      note: note ?? this.note,
      hasPhoto: hasPhoto ?? this.hasPhoto,
      photoPath: clearPhotoPath ? null : (photoPath ?? this.photoPath),
      photoUrl: clearPhotoUrl ? null : (photoUrl ?? this.photoUrl),
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      syncStatus: syncStatus ?? this.syncStatus,
      poskoName: poskoName ?? this.poskoName,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'client_id': clientId,
        'title': title,
        'quantity': quantity,
        'unit': unit,
        'urgency': urgency.name,
        'note': note,
        'has_photo': hasPhoto ? 1 : 0,
        'photo_path': photoPath,
        'photo_url': photoUrl,
        'latitude': latitude,
        'longitude': longitude,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
        'sync_status': syncStatus.name,
        'posko_name': poskoName,
      };

  factory Item.fromMap(Map<String, Object?> map) {
    final createdMs = (map['created_at'] as int?) ?? 0;
    final updatedMs = (map['updated_at'] as int?) ?? createdMs;
    final photoPath = map['photo_path'] as String?;
    final photoUrl = map['photo_url'] as String?;
    return Item(
      id: map['id'] as String,
      clientId: (map['client_id'] as String?) ?? 'need-${map['id']}',
      title: map['title'] as String,
      quantity: (map['quantity'] as num).toInt(),
      unit: map['unit'] as String,
      urgency: Urgency.fromName(map['urgency'] as String?),
      note: (map['note'] as String?) ?? '',
      hasPhoto: ((map['has_photo'] as int?) ?? 0) == 1 ||
          (photoPath != null && photoPath.isNotEmpty) ||
          (photoUrl != null && photoUrl.isNotEmpty),
      photoPath: photoPath,
      photoUrl: photoUrl,
      latitude: (map['latitude'] as num?)?.toDouble() ?? -6.9715,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 107.6191,
      createdAt: DateTime.fromMillisecondsSinceEpoch(createdMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs),
      syncStatus: SyncStatus.fromName(map['sync_status'] as String?),
      poskoName: (map['posko_name'] as String?) ?? 'Posko Demo',
    );
  }

  /// Membentuk [Item] dari baris respons `GET /api/sync` (kolom server).
  ///
  /// Jalur foto lokal (`photo_path`) milik server diabaikan karena itu path di HP
  /// perangkat lain; yang dipakai adalah `photo_url` dan, bila ada, path lokal [local].
  factory Item.fromServerMap(Map<String, dynamic> map, {Item? local}) {
    final createdMs = (map['created_at'] as num?)?.toInt() ?? 0;
    final updatedMs = (map['updated_at'] as num?)?.toInt() ?? createdMs;
    final serverUrl = map['photo_url'] as String?;
    final photoUrl =
        (serverUrl != null && serverUrl.isNotEmpty) ? serverUrl : local?.photoUrl;
    final localPath = local?.photoPath;
    final clientId = map['client_id'].toString();
    return Item(
      id: local?.id ?? (map['id'] ?? clientId).toString(),
      clientId: clientId,
      title: map['title'] as String,
      quantity: (map['quantity'] as num).toInt(),
      unit: map['unit'] as String,
      urgency: Urgency.fromName(map['urgency'] as String?),
      note: (map['note'] as String?) ?? '',
      hasPhoto: ((map['has_photo'] as num?)?.toInt() ?? 0) == 1 ||
          (photoUrl != null && photoUrl.isNotEmpty) ||
          (localPath != null && localPath.isNotEmpty),
      photoPath: localPath,
      photoUrl: photoUrl,
      latitude: (map['latitude'] as num?)?.toDouble() ?? -6.9715,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 107.6191,
      createdAt: DateTime.fromMillisecondsSinceEpoch(createdMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs),
      syncStatus: SyncStatus.sent,
      poskoName: (map['posko_name'] as String?) ?? 'Posko Demo',
    );
  }
}
