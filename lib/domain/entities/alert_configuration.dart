import 'expiration_urgency.dart';

class AlertConfiguration {
  final String id;
  final String name;
  final int daysThreshold;
  final ExpirationUrgency urgencyLevel;
  final String colorHex;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  const AlertConfiguration({
    required this.id,
    required this.name,
    required this.daysThreshold,
    required this.urgencyLevel,
    required this.colorHex,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  AlertConfiguration copyWith({
    String? id,
    String? name,
    int? daysThreshold,
    ExpirationUrgency? urgencyLevel,
    String? colorHex,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return AlertConfiguration(
      id: id ?? this.id,
      name: name ?? this.name,
      daysThreshold: daysThreshold ?? this.daysThreshold,
      urgencyLevel: urgencyLevel ?? this.urgencyLevel,
      colorHex: colorHex ?? this.colorHex,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AlertConfiguration &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
