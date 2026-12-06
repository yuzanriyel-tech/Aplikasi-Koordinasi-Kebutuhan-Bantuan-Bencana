/// Catatan log aktivitas sinkronisasi otomatis / manual (Modul C — FR-18).
class SyncLog {
  final String id;
  final DateTime syncedAt;
  final int totalAttempted;
  final int successCount;
  final int failedCount;
  final bool isSuccess;
  final String message;

  SyncLog({
    String? id,
    required this.syncedAt,
    required this.totalAttempted,
    required this.successCount,
    required this.failedCount,
    required this.isSuccess,
    required this.message,
  }) : id = id ?? syncedAt.microsecondsSinceEpoch.toString();

  Map<String, Object?> toMap() => {
        'id': id,
        'synced_at': syncedAt.millisecondsSinceEpoch,
        'total_attempted': totalAttempted,
        'success_count': successCount,
        'failed_count': failedCount,
        'is_success': isSuccess ? 1 : 0,
        'message': message,
      };

  factory SyncLog.fromMap(Map<String, Object?> map) {
    return SyncLog(
      id: map['id'] as String,
      syncedAt:
          DateTime.fromMillisecondsSinceEpoch((map['synced_at'] as int?) ?? 0),
      totalAttempted: (map['total_attempted'] as num?)?.toInt() ?? 0,
      successCount: (map['success_count'] as num?)?.toInt() ?? 0,
      failedCount: (map['failed_count'] as num?)?.toInt() ?? 0,
      isSuccess: ((map['is_success'] as int?) ?? 0) == 1,
      message: (map['message'] as String?) ?? '',
    );
  }
}
