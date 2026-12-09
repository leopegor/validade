import '../entities/sync_status.dart';

abstract class SyncRepository {
  Stream<SyncStatus> get syncStatusStream;
  SyncStatus get currentStatus;
  String? get lastError;
  Future<int> getPendingQueueCount();
  Future<List<SyncQueueItem>> getPendingQueueItems();
  Future<void> enqueueOperation({
    required String entityName,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
  });
  Future<void> syncNow({bool retryFailed = false});
  Future<void> clearCompletedQueue();
  Future<void> retryItem(String itemId);
  Future<void> resetCursor();
}
