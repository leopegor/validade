enum SyncStatus {
  synced('Sincronizado'),
  syncing('Sincronizando...'),
  offline('Offline'),
  pending('Pendente'),
  error('Erro de sincronização');

  final String label;
  const SyncStatus(this.label);
}

class SyncQueueItem {
  final String id;
  final String entityName;
  final String entityId;
  final String operation; // 'INSERT', 'UPDATE', 'DELETE'
  final String payloadJson;
  final int retryCount;
  final String status; // 'pending', 'processing', 'failed', 'completed'
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime updatedAt;

  const SyncQueueItem({
    required this.id,
    required this.entityName,
    required this.entityId,
    required this.operation,
    required this.payloadJson,
    this.retryCount = 0,
    this.status = 'pending',
    this.errorMessage,
    required this.createdAt,
    required this.updatedAt,
  });

  SyncQueueItem copyWith({
    String? id,
    String? entityName,
    String? entityId,
    String? operation,
    String? payloadJson,
    int? retryCount,
    String? status,
    String? errorMessage,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SyncQueueItem(
      id: id ?? this.id,
      entityName: entityName ?? this.entityName,
      entityId: entityId ?? this.entityId,
      operation: operation ?? this.operation,
      payloadJson: payloadJson ?? this.payloadJson,
      retryCount: retryCount ?? this.retryCount,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
