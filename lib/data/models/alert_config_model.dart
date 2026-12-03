import '../../domain/entities/alert_configuration.dart';
import '../../domain/entities/expiration_urgency.dart';

class AlertConfigModel extends AlertConfiguration {
  const AlertConfigModel({
    required super.id,
    required super.name,
    required super.daysThreshold,
    required super.urgencyLevel,
    required super.colorHex,
    super.isActive = true,
    required super.createdAt,
    required super.updatedAt,
  });

  factory AlertConfigModel.fromMap(Map<String, dynamic> map) {
    return AlertConfigModel(
      id: map['id'] as String,
      name: map['name'] as String,
      daysThreshold: (map['days_threshold'] as num).toInt(),
      urgencyLevel: ExpirationUrgency.fromCode(map['urgency_level'] as String?),
      colorHex: map['color_hex'] as String,
      isActive: map['is_active'] == 1 || map['is_active'] == true,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'days_threshold': daysThreshold,
      'urgency_level': urgencyLevel.name,
      'color_hex': colorHex,
      'is_active': isActive ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory AlertConfigModel.fromEntity(AlertConfiguration config) {
    return AlertConfigModel(
      id: config.id,
      name: config.name,
      daysThreshold: config.daysThreshold,
      urgencyLevel: config.urgencyLevel,
      colorHex: config.colorHex,
      isActive: config.isActive,
      createdAt: config.createdAt,
      updatedAt: config.updatedAt,
    );
  }
}
