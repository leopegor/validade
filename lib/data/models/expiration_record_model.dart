import '../../domain/entities/expiration_record.dart';
import '../../core/utils/date_formatter.dart';
import 'product_model.dart';
import 'sector_model.dart';

class ExpirationRecordModel extends ExpirationRecord {
  const ExpirationRecordModel({
    required super.id,
    required super.productId,
    required super.sectorId,
    required super.userId,
    super.batchNumber,
    required super.quantity,
    super.isApproximateQty = false,
    required super.expirationDate,
    super.status = 'active',
    super.notes,
    super.photoWebpBase64,
    required super.createdAt,
    required super.updatedAt,
    super.syncedAt,
    super.product,
    super.sector,
    super.userName,
    super.urgency,
    super.daysRemaining,
  });

  factory ExpirationRecordModel.fromMap(Map<String, dynamic> map) {
    DateTime parsedExpirationDate;
    final expVal = map['expiration_date'] as String;
    if (expVal.contains('T')) {
      parsedExpirationDate = DateTime.parse(expVal);
    } else {
      parsedExpirationDate =
          DateFormatter.parse(expVal) ?? DateTime.parse(expVal);
    }

    return ExpirationRecordModel(
      id: map['id'] as String,
      productId: map['product_id'] as String,
      sectorId: map['sector_id'] as String,
      userId: map['user_id'] as String,
      batchNumber: map['batch_number'] as String?,
      quantity: (map['quantity'] as num).toDouble(),
      isApproximateQty:
          map['is_approximate_qty'] == 1 || map['is_approximate_qty'] == true,
      expirationDate: parsedExpirationDate,
      status: (map['status'] as String?) ?? 'active',
      notes: map['notes'] as String?,
      photoWebpBase64: map['photo_webp_base64'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      syncedAt: map['synced_at'] != null
          ? DateTime.parse(map['synced_at'] as String)
          : null,
      userName: map['user_full_name'] as String?,
      product: map['product_name'] != null
          ? ProductModel(
              id: map['product_id'] as String,
              gtin: (map['product_gtin'] as String?) ?? '',
              name: map['product_name'] as String,
              brand: map['product_brand'] as String?,
              category: map['product_category'] as String?,
              description: map['product_description'] as String?,
              netContent: map['product_net_content'] as String?,
              primarySectorId: map['product_primary_sector_id'] as String?,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            )
          : null,
      sector: map['sector_name'] != null
          ? SectorModel(
              id: map['sector_id'] as String,
              name: map['sector_name'] as String,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            )
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'product_id': productId,
      'sector_id': sectorId,
      'user_id': userId,
      'batch_number': batchNumber,
      'quantity': quantity,
      'is_approximate_qty': isApproximateQty ? 1 : 0,
      'expiration_date': DateFormatter.toDbString(expirationDate),
      'status': status,
      'notes': notes,
      if (photoWebpBase64 != null) 'photo_webp_base64': photoWebpBase64,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'synced_at': syncedAt?.toUtc().toIso8601String(),
    };
  }

  factory ExpirationRecordModel.fromEntity(ExpirationRecord record) {
    return ExpirationRecordModel(
      id: record.id,
      productId: record.productId,
      sectorId: record.sectorId,
      userId: record.userId,
      batchNumber: record.batchNumber,
      quantity: record.quantity,
      isApproximateQty: record.isApproximateQty,
      expirationDate: record.expirationDate,
      status: record.status,
      notes: record.notes,
      photoWebpBase64: record.photoWebpBase64,
      createdAt: record.createdAt,
      updatedAt: record.updatedAt,
      syncedAt: record.syncedAt,
      product: record.product,
      sector: record.sector,
      userName: record.userName,
      urgency: record.urgency,
      daysRemaining: record.daysRemaining,
    );
  }
}
