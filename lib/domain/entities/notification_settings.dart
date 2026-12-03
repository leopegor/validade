class NotificationSettings {
  final String id;
  final String userId;
  final bool pushEnabled;
  final bool dailyDigest;
  final String preferredHour; // Ex: '08:00'
  final bool notifyOnCritical;
  final bool notifyOnWarning;
  final DateTime updatedAt;

  const NotificationSettings({
    required this.id,
    required this.userId,
    this.pushEnabled = true,
    this.dailyDigest = true,
    this.preferredHour = '08:00',
    this.notifyOnCritical = true,
    this.notifyOnWarning = true,
    required this.updatedAt,
  });

  NotificationSettings copyWith({
    String? id,
    String? userId,
    bool? pushEnabled,
    bool? dailyDigest,
    String? preferredHour,
    bool? notifyOnCritical,
    bool? notifyOnWarning,
    DateTime? updatedAt,
  }) {
    return NotificationSettings(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      pushEnabled: pushEnabled ?? this.pushEnabled,
      dailyDigest: dailyDigest ?? this.dailyDigest,
      preferredHour: preferredHour ?? this.preferredHour,
      notifyOnCritical: notifyOnCritical ?? this.notifyOnCritical,
      notifyOnWarning: notifyOnWarning ?? this.notifyOnWarning,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
