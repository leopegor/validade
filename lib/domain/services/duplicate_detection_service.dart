import '../entities/expiration_record.dart';
import '../../core/utils/date_formatter.dart';

class DuplicateDetectionService {
  /// Normaliza número do lote (trata string vazia e espaços como null)
  static String? normalizeBatch(String? batch) {
    if (batch == null) return null;
    final trimmed = batch.trim();
    return trimmed.isEmpty ? null : trimmed.toUpperCase();
  }

  /// Verifica se dois registros são considerados duplicados pelas regras canônicas
  static bool areDuplicates({
    required String productIdA,
    required String sectorIdA,
    required DateTime expirationDateA,
    required String? batchNumberA,
    required String productIdB,
    required String sectorIdB,
    required DateTime expirationDateB,
    required String? batchNumberB,
  }) {
    if (productIdA != productIdB) return false;
    if (sectorIdA != sectorIdB) return false;

    // Compara apenas a data (sem horas)
    final dateStrA = DateFormatter.toDbString(expirationDateA);
    final dateStrB = DateFormatter.toDbString(expirationDateB);
    if (dateStrA != dateStrB) return false;

    final normBatchA = normalizeBatch(batchNumberA);
    final normBatchB = normalizeBatch(batchNumberB);

    return normBatchA == normBatchB;
  }

  /// Encontra um registro existente duplicado em uma lista de registros
  static ExpirationRecord? findDuplicate({
    required String productId,
    required String sectorId,
    required DateTime expirationDate,
    required String? batchNumber,
    required List<ExpirationRecord> existingRecords,
    String? excludeRecordId,
  }) {
    for (final existing in existingRecords) {
      if (excludeRecordId != null && existing.id == excludeRecordId) {
        continue;
      }

      final isDup = areDuplicates(
        productIdA: productId,
        sectorIdA: sectorId,
        expirationDateA: expirationDate,
        batchNumberA: batchNumber,
        productIdB: existing.productId,
        sectorIdB: existing.sectorId,
        expirationDateB: existing.expirationDate,
        batchNumberB: existing.batchNumber,
      );

      if (isDup) {
        return existing;
      }
    }
    return null;
  }

  /// Soma a quantidade ao registro existente preservando integridade
  static ExpirationRecord mergeQuantity({
    required ExpirationRecord existing,
    required double additionalQuantity,
    bool? isApproximate,
  }) {
    final newQuantity = existing.quantity + additionalQuantity;
    return existing.copyWith(
      quantity: newQuantity,
      isApproximateQty: isApproximate ?? existing.isApproximateQty,
      status: newQuantity > 0 ? 'active' : 'closed',
      updatedAt: DateTime.now().toUtc(),
    );
  }
}
