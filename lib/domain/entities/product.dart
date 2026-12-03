import '../../core/constants/units.dart';

class Product {
  final String id;
  final String gtin;
  final String name;
  final String? brand;
  final String? category;
  final String? description;
  final ProductUnit unit;
  final String? netContent;
  final String? primarySectorId;
  final bool isActive;
  final String source; // 'manual', 'open_food_facts', 'import'
  final DateTime createdAt;
  final DateTime updatedAt;

  const Product({
    required this.id,
    required this.gtin,
    required this.name,
    this.brand,
    this.category,
    this.description,
    this.unit = ProductUnit.un,
    this.netContent,
    this.primarySectorId,
    this.isActive = true,
    this.source = 'manual',
    required this.createdAt,
    required this.updatedAt,
  });

  String get displayNameWithBrand {
    if (brand != null && brand!.trim().isNotEmpty) {
      return '$name ($brand)';
    }
    return name;
  }

  bool get isCatalogSuggestion =>
      const {'oscbr', 'open_food_facts', 'pague_menos'}.contains(source);

  Product copyWith({
    String? id,
    String? gtin,
    String? name,
    String? brand,
    String? category,
    String? description,
    ProductUnit? unit,
    String? netContent,
    String? primarySectorId,
    bool? isActive,
    String? source,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Product(
      id: id ?? this.id,
      gtin: gtin ?? this.gtin,
      name: name ?? this.name,
      brand: brand ?? this.brand,
      category: category ?? this.category,
      description: description ?? this.description,
      unit: unit ?? this.unit,
      netContent: netContent ?? this.netContent,
      primarySectorId: primarySectorId ?? this.primarySectorId,
      isActive: isActive ?? this.isActive,
      source: source ?? this.source,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Product && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
