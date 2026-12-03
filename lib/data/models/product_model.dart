import '../../domain/entities/product.dart';
import '../../core/constants/units.dart';

class ProductModel extends Product {
  const ProductModel({
    required super.id,
    required super.gtin,
    required super.name,
    super.brand,
    super.category,
    super.description,
    super.unit = ProductUnit.un,
    super.netContent,
    super.primarySectorId,
    super.isActive = true,
    super.source = 'manual',
    required super.createdAt,
    required super.updatedAt,
  });

  factory ProductModel.fromMap(Map<String, dynamic> map) {
    return ProductModel(
      id: map['id'] as String,
      gtin: map['gtin'] as String,
      name: map['name'] as String,
      brand: map['brand'] as String?,
      category: map['category'] as String?,
      description: map['description'] as String?,
      unit: ProductUnit.fromCode(map['unit'] as String?),
      netContent: map['net_content'] as String?,
      primarySectorId: map['primary_sector_id'] as String?,
      isActive: map['is_active'] == 1 || map['is_active'] == true,
      source: (map['source'] as String?) ?? 'manual',
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'gtin': gtin,
      'name': name,
      'brand': brand,
      'category': category,
      'description': description,
      'unit': unit.code,
      'net_content': netContent,
      'primary_sector_id': primarySectorId,
      'is_active': isActive ? 1 : 0,
      'source': source,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory ProductModel.fromEntity(Product product) {
    return ProductModel(
      id: product.id,
      gtin: product.gtin,
      name: product.name,
      brand: product.brand,
      category: product.category,
      description: product.description,
      unit: product.unit,
      netContent: product.netContent,
      primarySectorId: product.primarySectorId,
      isActive: product.isActive,
      source: product.source,
      createdAt: product.createdAt,
      updatedAt: product.updatedAt,
    );
  }
}
