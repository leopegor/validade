import '../../domain/entities/notification_settings.dart';

class NotificationSettingsModel extends NotificationSettings {
  const NotificationSettingsModel({
    required super.id,
    required super.userId,
    super.pushEnabled = true,
    super.dailyDigest = true,
    super.preferredHour = '08:00',
    super.notifyOnCritical = true,
    super.notifyOnWarning = true,
    required super.updatedAt,
  });

  factory NotificationSettingsModel.fromMap(Map<String, dynamic> map) {
    return NotificationSettingsModel(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      pushEnabled: map['push_enabled'] == 1 || map['push_enabled'] == true,
      dailyDigest: map['daily_digest'] == 1 || map['daily_digest'] == true,
      preferredHour: (map['preferred_hour'] as String?) ?? '08:00',
      notifyOnCritical:
          map['notify_on_critical'] == 1 || map['notify_on_critical'] == true,
      notifyOnWarning:
          map['notify_on_warning'] == 1 || map['notify_on_warning'] == true,
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'push_enabled': pushEnabled ? 1 : 0,
      'daily_digest': dailyDigest ? 1 : 0,
      'preferred_hour': preferredHour,
      'notify_on_critical': notifyOnCritical ? 1 : 0,
      'notify_on_warning': notifyOnWarning ? 1 : 0,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory NotificationSettingsModel.fromEntity(NotificationSettings settings) {
    return NotificationSettingsModel(
      id: settings.id,
      userId: settings.userId,
      pushEnabled: settings.pushEnabled,
      dailyDigest: settings.dailyDigest,
      preferredHour: settings.preferredHour,
      notifyOnCritical: settings.notifyOnCritical,
      notifyOnWarning: settings.notifyOnWarning,
      updatedAt: settings.updatedAt,
    );
  }
}
