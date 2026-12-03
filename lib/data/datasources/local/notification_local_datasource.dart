import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'app_database.dart';

class NotificationLocalDataSource {
  final AppDatabase _dbManager;

  NotificationLocalDataSource([AppDatabase? dbManager])
    : _dbManager = dbManager ?? AppDatabase.instance;

  Future<Database> get _db => _dbManager.database;

  Future<bool> recordEventOnce({
    required String userId,
    required String recordId,
    required String bandKey,
    required String eventKey,
  }) async {
    final db = await _db;
    final inserted = await db.insert('notification_events', {
      'id': const Uuid().v4(),
      'user_id': userId,
      'record_id': recordId,
      'band_key': bandKey,
      'event_key': eventKey,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    return inserted > 0;
  }

  Future<bool> hasEvent({
    required String userId,
    required String recordId,
    required String bandKey,
    required String eventKey,
  }) async {
    final db = await _db;
    final rows = await db.query(
      'notification_events',
      where: 'user_id = ? AND record_id = ? AND band_key = ? AND event_key = ?',
      whereArgs: [userId, recordId, bandKey, eventKey],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> clearUserEvents(String userId) async {
    final db = await _db;
    await db.delete(
      'notification_events',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
  }
}
