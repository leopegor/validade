import 'package:sqflite/sqflite.dart';

Future<void> executeMigrationV2(Database db) async {
  await db.execute('ALTER TABLE users ADD COLUMN session_token_hash TEXT');
  await db.execute('ALTER TABLE users ADD COLUMN session_expires_at TEXT');
  await db.execute('ALTER TABLE sync_queue ADD COLUMN next_attempt_at TEXT');

  await db.execute('''
    CREATE TABLE IF NOT EXISTS notification_events (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      record_id TEXT NOT NULL,
      band_key TEXT NOT NULL,
      event_key TEXT NOT NULL,
      created_at TEXT NOT NULL,
      UNIQUE(user_id, record_id, band_key, event_key),
      FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
    )
  ''');
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_notification_events_lookup ON notification_events(user_id, record_id)',
  );

  await db.execute('''
    CREATE TABLE IF NOT EXISTS app_configurations (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');

  await db.execute('''
    DELETE FROM sync_queue WHERE id NOT IN (
      SELECT MIN(id) FROM sync_queue GROUP BY entity_name, entity_id
    )
  ''');
  await db.execute(
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_sync_queue_entity ON sync_queue(entity_name, entity_id)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_sync_queue_next_attempt ON sync_queue(status, next_attempt_at)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_expiration_duplicate_check ON expiration_records(product_id, sector_id, batch_number, expiration_date)',
  );

  final now = DateTime.now().toUtc().toIso8601String();
  await db.insert('app_configurations', {
    'key': 'notification_frequency',
    'value': 'band_entry',
    'updated_at': now,
  }, conflictAlgorithm: ConflictAlgorithm.ignore);
  await db.insert('app_configurations', {
    'key': 'digest_preferred_hour',
    'value': '08:00',
    'updated_at': now,
  }, conflictAlgorithm: ConflictAlgorithm.ignore);

  final demoEmails = ['admin@supermercado.com', 'funcionario@supermercado.com'];
  for (final email in demoEmails) {
    final rows = await db.query(
      'users',
      where: 'email = ?',
      whereArgs: [email],
    );
    for (final row in rows) {
      final id = row['id'] as String;
      final records = await db.query(
        'expiration_records',
        where: 'user_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (records.isNotEmpty) continue;
      await db.delete(
        'notification_settings',
        where: 'user_id = ?',
        whereArgs: [id],
      );
      await db.delete('users', where: 'id = ?', whereArgs: [id]);
    }
  }
}
