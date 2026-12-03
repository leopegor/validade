import 'package:sqflite/sqflite.dart';

import '../../models/alert_config_model.dart';
import '../../models/notification_settings_model.dart';
import 'app_database.dart';

class ConfigLocalDataSource {
  final AppDatabase _dbManager;

  ConfigLocalDataSource([AppDatabase? dbManager])
    : _dbManager = dbManager ?? AppDatabase.instance;

  Future<Database> get _db => _dbManager.database;

  Future<List<AlertConfigModel>> getAlertConfigurations() async {
    final db = await _db;
    final results = await db.query(
      'alert_configurations',
      orderBy: 'days_threshold DESC',
    );
    return results.map((m) => AlertConfigModel.fromMap(m)).toList();
  }

  Future<AlertConfigModel> saveAlertConfiguration(
    AlertConfigModel config, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    await db.insert(
      'alert_configurations',
      config.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return config;
  }

  Future<void> deleteAlertConfiguration(
    String id, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    await db.delete('alert_configurations', where: 'id = ?', whereArgs: [id]);
  }

  Future<NotificationSettingsModel> getNotificationSettings(
    String userId,
  ) async {
    final db = await _db;
    final results = await db.query(
      'notification_settings',
      where: 'user_id = ?',
      whereArgs: [userId],
      limit: 1,
    );

    if (results.isEmpty) {
      // Cria configuração padrão se não existir
      final defaultSettings = NotificationSettingsModel(
        id: 'notif-$userId',
        userId: userId,
        pushEnabled: true,
        dailyDigest: true,
        preferredHour: '08:00',
        notifyOnCritical: true,
        notifyOnWarning: true,
        updatedAt: DateTime.now().toUtc(),
      );
      await saveNotificationSettings(defaultSettings);
      return defaultSettings;
    }

    return NotificationSettingsModel.fromMap(results.first);
  }

  Future<DateTime?> getAlertConfigUpdatedAt(
    String id, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final rows = await db.query(
      'alert_configurations',
      columns: ['updated_at'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DateTime.tryParse(rows.first['updated_at'] as String)?.toUtc();
  }

  Future<DateTime?> getNotificationSettingsUpdatedAt(
    String id, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final rows = await db.query(
      'notification_settings',
      columns: ['updated_at'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DateTime.tryParse(rows.first['updated_at'] as String)?.toUtc();
  }

  Future<String?> getAppConfig(String key) async {
    final db = await _db;
    final rows = await db.query(
      'app_configurations',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<DateTime?> getAppConfigUpdatedAt(
    String key, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final rows = await db.query(
      'app_configurations',
      columns: ['updated_at'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DateTime.tryParse(rows.first['updated_at'] as String)?.toUtc();
  }

  Future<void> saveAppConfig(
    String key,
    String value, {
    DateTime? updatedAt,
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final values = {
      'key': key,
      'value': value,
      'updated_at': (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
    };
    final count = await db.update(
      'app_configurations',
      values,
      where: 'key = ?',
      whereArgs: [key],
    );
    if (count == 0) await db.insert('app_configurations', values);
  }

  Future<void> saveNotificationSettings(
    NotificationSettingsModel settings, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    await db.insert(
      'notification_settings',
      settings.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
