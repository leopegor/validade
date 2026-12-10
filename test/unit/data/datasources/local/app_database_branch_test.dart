import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/data/datasources/local/app_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cada filial reabre somente seu próprio banco e fila', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    final directory = await Directory.systemTemp.createTemp(
      'validade-db-scope-',
    );
    final originalPath = await databaseFactory.getDatabasesPath();
    await databaseFactory.setDatabasesPath(directory.path);
    final manager = AppDatabase.instance;
    addTearDown(() async {
      await manager.close();
      await databaseFactory.setDatabasesPath(originalPath);
      await directory.delete(recursive: true);
    });

    const home = '00000000-0000-4000-8000-000000000111';
    const other = '00000000-0000-4000-8000-000000000222';
    Future<void> enqueue(String label) async {
      final database = await manager.database;
      await database.insert('sync_queue', {
        'id': label,
        'entity_name': 'products',
        'entity_id': label,
        'operation': 'INSERT',
        'payload_json': '{}',
        'retry_count': 0,
        'status': 'pending',
        'created_at': '2026-12-09T12:00:00Z',
        'updated_at': '2026-12-09T12:00:00Z',
      });
    }

    Future<List<Object?>> queue() async {
      final rows = await (await manager.database).query(
        'sync_queue',
        columns: ['id'],
      );
      return rows.map((row) => row['id']).toList();
    }

    await manager.useBranchDatabase(home, useLegacy: true);
    await enqueue('home-product');
    await manager.useBranchDatabase(other, useLegacy: false);
    expect(await queue(), isEmpty);
    await enqueue('other-product');

    await manager.useBranchDatabase(home, useLegacy: true);
    expect(await queue(), ['home-product']);
    await manager.useBranchDatabase(other, useLegacy: false);
    expect(await queue(), ['other-product']);
  });
}
