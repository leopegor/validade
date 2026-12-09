import 'product.dart';
import 'sector.dart';
import 'expiration_urgency.dart';

class ExpirationRecord {
  final String id;
  final String productId;
  final String sectorId;
  final String userId;
  final String? batchNumber;
  final double quantity;
  final bool isApproximateQty;
  final DateTime expirationDate;
  final String status; // 'active', 'closed'
  final String? notes;
  final String? photoWebpBase64;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? syncedAt;

  // Objetos relacionados resolvidos opcionalmente para exibição rica
  final Product? product;
  final Sector? sector;
  final String? userName;
  final ExpirationUrgency? urgency;
  final int? daysRemaining;

  const ExpirationRecord({
    required this.id,
    required this.productId,
    required this.sectorId,
    required this.userId,
    this.batchNumber,
    required this.quantity,
    this.isApproximateQty = false,
    required this.expirationDate,
    this.status = 'active',
    this.notes,
    this.photoWebpBase64,
    required this.createdAt,
    required this.updatedAt,
    this.syncedAt,
    this.product,
    this.sector,
    this.userName,
    this.urgency,
    this.daysRemaining,
  });

  bool get isClosed => status == 'closed' || quantity <= 0;
  bool get isActive => status == 'active' && quantity > 0;
  bool get hasBatch => batchNumber != null && batchNumber!.trim().isNotEmpty;

  ExpirationRecord copyWith({
    String? id,
    String? productId,
    String? sectorId,
    String? userId,
    String? batchNumber,
    double? quantity,
    bool? isApproximateQty,
    DateTime? expirationDate,
    String? status,
    String? notes,
    String? photoWebpBase64,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? syncedAt,
    Product? product,
    Sector? sector,
    String? userName,
    ExpirationUrgency? urgency,
    int? daysRemaining,
  }) {
    return ExpirationRecord(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      sectorId: sectorId ?? this.sectorId,
      userId: userId ?? this.userId,
      batchNumber: batchNumber ?? this.batchNumber,
      quantity: quantity ?? this.quantity,
      isApproximateQty: isApproximateQty ?? this.isApproximateQty,
      expirationDate: expirationDate ?? this.expirationDate,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      photoWebpBase64: photoWebpBase64 ?? this.photoWebpBase64,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      syncedAt: syncedAt ?? this.syncedAt,
      product: product ?? this.product,
      sector: sector ?? this.sector,
      userName: userName ?? this.userName,
      urgency: urgency ?? this.urgency,
      daysRemaining: daysRemaining ?? this.daysRemaining,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExpirationRecord &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
