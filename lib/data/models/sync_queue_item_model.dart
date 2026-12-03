import '../../domain/entities/sync_status.dart';

class SyncQueueItemModel extends SyncQueueItem {
  const SyncQueueItemModel({
    required super.id,
    required super.entityName,
    required super.entityId,
    required super.operation,
    required super.payloadJson,
    super.retryCount = 0,
    super.status = 'pending',
    super.errorMessage,
    required super.createdAt,
    required super.updatedAt,
  });

  factory SyncQueueItemModel.fromMap(Map<String, dynamic> map) {
    return SyncQueueItemModel(
      id: map['id'] as String,
      entityName: map['entity_name'] as String,
      entityId: map['entity_id'] as String,
      operation: map['operation'] as String,
      payloadJson: map['payload_json'] as String,
      retryCount: (map['retry_count'] as num?)?.toInt() ?? 0,
      status: (map['status'] as String?) ?? 'pending',
      errorMessage: map['error_message'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'entity_name': entityName,
      'entity_id': entityId,
      'operation': operation,
      'payload_json': payloadJson,
      'retry_count': retryCount,
      'status': status,
      'error_message': errorMessage,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory SyncQueueItemModel.fromEntity(SyncQueueItem item) {
    return SyncQueueItemModel(
      id: item.id,
      entityName: item.entityName,
      entityId: item.entityId,
      operation: item.operation,
      payloadJson: item.payloadJson,
      retryCount: item.retryCount,
      status: item.status,
      errorMessage: item.errorMessage,
      createdAt: item.createdAt,
      updatedAt: item.updatedAt,
    );
  }
}
