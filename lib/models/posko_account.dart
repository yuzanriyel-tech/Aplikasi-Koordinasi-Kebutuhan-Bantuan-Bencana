import 'posko_location.dart';

class PoskoAccount {
  final String phone;
  final String name;
  final String poskoName;
  final String passwordHash;
  final PoskoLocation location;
  final DateTime createdAt;
  final DateTime updatedAt;

  const PoskoAccount({
    required this.phone,
    required this.name,
    required this.poskoName,
    required this.passwordHash,
    required this.location,
    required this.createdAt,
    required this.updatedAt,
  });

  PoskoAccount copyWith({
    String? phone,
    String? name,
    String? poskoName,
    String? passwordHash,
    PoskoLocation? location,
    DateTime? updatedAt,
  }) {
    return PoskoAccount(
      phone: phone ?? this.phone,
      name: name ?? this.name,
      poskoName: poskoName ?? this.poskoName,
      passwordHash: passwordHash ?? this.passwordHash,
      location: location ?? this.location,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  Map<String, Object?> toMap() => {
        'phone': phone,
        'name': name,
        'posko_name': poskoName,
        'password_hash': passwordHash,
        'latitude': location.latitude,
        'longitude': location.longitude,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory PoskoAccount.fromMap(Map<String, Object?> map) {
    final createdMs = (map['created_at'] as int?) ?? 0;
    final updatedMs = (map['updated_at'] as int?) ?? createdMs;
    return PoskoAccount(
      phone: map['phone'] as String,
      name: map['name'] as String,
      poskoName: map['posko_name'] as String,
      passwordHash: map['password_hash'] as String,
      location: PoskoLocation(
        (map['latitude'] as num?)?.toDouble() ??
            PoskoLocation.fallback.latitude,
        (map['longitude'] as num?)?.toDouble() ??
            PoskoLocation.fallback.longitude,
      ),
      createdAt: DateTime.fromMillisecondsSinceEpoch(createdMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs),
    );
  }
}
