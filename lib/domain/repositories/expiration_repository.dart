import '../entities/expiration_record.dart';

abstract class ExpirationRepository {
  Future<List<ExpirationRecord>> getRecords({
    String? sectorId,
    String? productId,
    String? userId,
    bool includeClosed = false,
  });
  Future<List<ExpirationRecord>> getExpiredRecords({String? sectorId});
  Future<ExpirationRecord?> getRecordById(String id);
  Future<ExpirationRecord?> findDuplicate({
    required String productId,
    required String sectorId,
    required String? batchNumber,
    required DateTime expirationDate,
  });
  Future<ExpirationRecord> saveRecord(ExpirationRecord record);
  Future<List<ExpirationRecord>> saveMultipleRecords(
    List<ExpirationRecord> records,
  );
  Future<ExpirationRecord> updateRecord(ExpirationRecord record);
  Future<void> updateRecordQuantity(String recordId, double newQuantity);
  Future<void> deleteRecord(
    String recordId, {
    required String requestedByUserId,
    required bool isAdmin,
  });
}
