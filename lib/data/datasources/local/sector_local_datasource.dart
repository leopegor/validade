import 'package:sqflite/sqflite.dart';

import '../../models/sector_model.dart';
import 'app_database.dart';

class SectorLocalDataSource {
  final AppDatabase _dbManager;

  SectorLocalDataSource([AppDatabase? dbManager])
    : _dbManager = dbManager ?? AppDatabase.instance;

  Future<Database> get _db => _dbManager.database;

  Future<List<SectorModel>> getSectors({bool includeInactive = false}) async {
    final db = await _db;
    final where = includeInactive ? null : 'is_active = 1';
    final results = await db.query(
      'sectors',
      where: where,
      orderBy: 'display_order ASC, name ASC',
    );
    return results.map((m) => SectorModel.fromMap(m)).toList();
  }

  Future<SectorModel?> getSectorById(String id) async {
    final db = await _db;
    final results = await db.query(
      'sectors',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (results.isEmpty) return null;
    return SectorModel.fromMap(results.first);
  }

  Future<SectorModel> saveSector(
    SectorModel sector, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final values = sector.toMap();
    final count = await db.update(
      'sectors',
      values,
      where: 'id = ?',
      whereArgs: [sector.id],
    );
    if (count == 0) await db.insert('sectors', values);
    return sector;
  }

  Future<DateTime?> getUpdatedAt(
    String id, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final rows = await db.query(
      'sectors',
      columns: ['updated_at'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DateTime.tryParse(rows.first['updated_at'] as String)?.toUtc();
  }

  Future<void> setSectorActiveStatus(
    String sectorId,
    bool isActive, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    await db.update(
      'sectors',
      {
        'is_active': isActive ? 1 : 0,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [sectorId],
    );
  }
}
