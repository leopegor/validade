import 'package:sqflite/sqflite.dart';

import 'migration_v1.dart';
import 'migration_v2.dart';

class SchemaMigrations {
  static const int currentVersion = 3;

  static Future<void> onConfigure(Database db) async {
    // Habilita chaves estrangeiras no SQLite
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> onCreate(Database db, int version) async {
    await onUpgrade(db, 0, currentVersion);
  }

  static Future<void> onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    for (int v = oldVersion + 1; v <= newVersion; v++) {
      switch (v) {
        case 1:
          await executeMigrationV1(db);
          break;
        case 2:
          await executeMigrationV2(db);
          break;
        case 3:
          await db.execute(
            'ALTER TABLE expiration_records ADD COLUMN photo_webp_base64 TEXT',
          );
          break;
      }
    }
  }
}
