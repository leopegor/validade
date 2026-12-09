import 'package:sqflite/sqflite.dart';

import '../../models/sync_queue_item_model.dart';
import 'app_database.dart';

class SyncQueueLocalDataSource {
  final AppDatabase _dbManager;

  SyncQueueLocalDataSource([AppDatabase? dbManager])
    : _dbManager = dbManager ?? AppDatabase.instance;

  Future<Database> get _db => _dbManager.database;

  Future<void> enqueueItem(
    SyncQueueItemModel item, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    await db.insert(
      'sync_queue',
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<SyncQueueItemModel>> getPendingItems() async {
    final db = await _db;
    final results = await db.query(
      'sync_queue',
      where: "status IN ('pending', 'failed', 'processing')",
      orderBy: 'created_at ASC',
    );
    return results.map((m) => SyncQueueItemModel.fromMap(m)).toList();
  }

  Future<List<SyncQueueItemModel>> getSchedulableItems({
    required DateTime now,
    required DateTime staleBefore,
    int maxRetries = 5,
  }) async {
    final db = await _db;
    final results = await db.rawQuery(
      '''
      SELECT * FROM sync_queue
      WHERE retry_count < ? AND (
        (status = 'pending' AND (next_attempt_at IS NULL OR next_attempt_at <= ?)) OR
        (status = 'failed' AND (next_attempt_at IS NULL OR next_attempt_at <= ?)) OR
        (status = 'processing' AND updated_at <= ?)
      )
      ORDER BY created_at ASC
      ''',
      [
        maxRetries,
        now.toUtc().toIso8601String(),
        now.toUtc().toIso8601String(),
        staleBefore.toUtc().toIso8601String(),
      ],
    );
    return results.map((m) => SyncQueueItemModel.fromMap(m)).toList();
  }

  Future<Set<String>> getPendingEntityKeys({DatabaseExecutor? executor}) async {
    final db = executor ?? await _db;
    final results = await db.rawQuery(
      "SELECT entity_name, entity_id FROM sync_queue WHERE status IN ('pending', 'failed', 'processing')",
    );
    return results.map((m) => '${m['entity_name']}:${m['entity_id']}').toSet();
  }

  Future<int> getPendingCount() async {
    final db = await _db;
    final result = await db.rawQuery(
      "SELECT COUNT(*) as count FROM sync_queue WHERE status IN ('pending', 'failed', 'processing')",
    );
    return (result.first['count'] as num?)?.toInt() ?? 0;
  }

  Future<void> updateItemStatus({
    required String id,
    required String status,
    String? errorMessage,
    DateTime? nextAttemptAt,
    bool incrementRetry = false,
    bool resetRetry = false,
  }) async {
    final db = await _db;
    final updates = <String, dynamic>{
      'status': status,
      'error_message': errorMessage,
      'next_attempt_at': nextAttemptAt?.toUtc().toIso8601String(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    if (resetRetry) {
      await db.rawUpdate(
        '''
        UPDATE sync_queue
        SET status = ?, error_message = ?, next_attempt_at = ?, retry_count = 0, updated_at = ?
        WHERE id = ?
        ''',
        [
          status,
          errorMessage,
          updates['next_attempt_at'],
          updates['updated_at'],
          id,
        ],
      );
    } else if (incrementRetry) {
      await db.rawUpdate(
        '''
        UPDATE sync_queue
        SET status = ?, error_message = ?, next_attempt_at = ?, retry_count = retry_count + 1, updated_at = ?
        WHERE id = ?
        ''',
        [
          status,
          errorMessage,
          updates['next_attempt_at'],
          updates['updated_at'],
          id,
        ],
      );
    } else {
      await db.update('sync_queue', updates, where: 'id = ?', whereArgs: [id]);
    }
  }

  Future<void> rescheduleFailedItems() async {
    final db = await _db;
    await db.update('sync_queue', {
      'status': 'pending',
      'retry_count': 0,
      'next_attempt_at': null,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, where: "status = 'failed'");
  }

  Future<void> removeItem(String id) async {
    final db = await _db;
    await db.delete('sync_queue', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearCompleted() async {
    final db = await _db;
    await db.delete('sync_queue', where: "status = 'completed'");
  }
}
