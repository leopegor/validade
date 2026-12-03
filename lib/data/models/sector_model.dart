import '../../domain/entities/sector.dart';

class SectorModel extends Sector {
  const SectorModel({
    required super.id,
    required super.name,
    super.description,
    super.displayOrder = 0,
    super.isActive = true,
    required super.createdAt,
    required super.updatedAt,
  });

  factory SectorModel.fromMap(Map<String, dynamic> map) {
    return SectorModel(
      id: map['id'] as String,
      name: map['name'] as String,
      description: map['description'] as String?,
      displayOrder: (map['display_order'] as num?)?.toInt() ?? 0,
      isActive: map['is_active'] == 1 || map['is_active'] == true,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'display_order': displayOrder,
      'is_active': isActive ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory SectorModel.fromEntity(Sector sector) {
    return SectorModel(
      id: sector.id,
      name: sector.name,
      description: sector.description,
      displayOrder: sector.displayOrder,
      isActive: sector.isActive,
      createdAt: sector.createdAt,
      updatedAt: sector.updatedAt,
    );
  }
}
