import 'package:sqflite/sqflite.dart';

import '../../models/expiration_record_model.dart';
import '../../../core/utils/date_formatter.dart';
import 'app_database.dart';

class ExpirationLocalDataSource {
  final AppDatabase _dbManager;

  ExpirationLocalDataSource([AppDatabase? dbManager])
    : _dbManager = dbManager ?? AppDatabase.instance;

  Future<Database> get _db => _dbManager.database;

  static const String _joinedSelectQuery = '''
    SELECT 
      e.*,
      p.name AS product_name,
      p.brand AS product_brand,
      p.category AS product_category,
      p.description AS product_description,
      p.gtin AS product_gtin,
      p.unit AS product_unit,
      p.net_content AS product_net_content,
      p.primary_sector_id AS product_primary_sector_id,
      s.name AS sector_name,
      u.full_name AS user_full_name
    FROM expiration_records e
    LEFT JOIN products p ON e.product_id = p.id
    LEFT JOIN sectors s ON e.sector_id = s.id
    LEFT JOIN users u ON e.user_id = u.id
  ''';

  Future<List<ExpirationRecordModel>> getRecords({
    String? sectorId,
    String? productId,
    String? userId,
    bool includeClosed = false,
  }) async {
    final db = await _db;
    final whereClauses = <String>["e.status != 'deleted'"];
    final whereArgs = <dynamic>[];

    if (!includeClosed) {
      whereClauses.add("e.status = 'active' AND e.quantity > 0");
    }

    if (sectorId != null && sectorId.isNotEmpty) {
      whereClauses.add('e.sector_id = ?');
      whereArgs.add(sectorId);
    }

    if (productId != null && productId.isNotEmpty) {
      whereClauses.add('e.product_id = ?');
      whereArgs.add(productId);
    }

    if (userId != null && userId.isNotEmpty) {
      whereClauses.add('e.user_id = ?');
      whereArgs.add(userId);
    }

    final whereString = whereClauses.isNotEmpty
        ? 'WHERE ${whereClauses.join(' AND ')}'
        : '';
    final query =
        '$_joinedSelectQuery $whereString ORDER BY e.expiration_date ASC';

    final results = await db.rawQuery(query, whereArgs);
    return results.map((m) => ExpirationRecordModel.fromMap(m)).toList();
  }

  Future<List<ExpirationRecordModel>> getExpiredRecords({
    String? sectorId,
  }) async {
    final db = await _db;
    final todayStr = DateFormatter.toDbString(DateTime.now());

    final whereClauses = <String>[
      "e.status = 'active'",
      'e.quantity > 0',
      'e.expiration_date < ?',
    ];
    final whereArgs = <dynamic>[todayStr];

    if (sectorId != null && sectorId.isNotEmpty) {
      whereClauses.add('e.sector_id = ?');
      whereArgs.add(sectorId);
    }

    final query =
        '$_joinedSelectQuery WHERE ${whereClauses.join(' AND ')} ORDER BY e.expiration_date ASC';
    final results = await db.rawQuery(query, whereArgs);
    return results.map((m) => ExpirationRecordModel.fromMap(m)).toList();
  }

  Future<ExpirationRecordModel?> getRecordById(String id) async {
    final db = await _db;
    final query = '$_joinedSelectQuery WHERE e.id = ? LIMIT 1';
    final results = await db.rawQuery(query, [id]);
    if (results.isEmpty) return null;
    return ExpirationRecordModel.fromMap(results.first);
  }

  Future<ExpirationRecordModel> saveRecord(
    ExpirationRecordModel record, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    await db.insert(
      'expiration_records',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return record;
  }

  Future<List<ExpirationRecordModel>> saveMultipleRecords(
    List<ExpirationRecordModel> records, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    for (final record in records) {
      await db.insert(
        'expiration_records',
        record.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    return records;
  }

  Future<ExpirationRecordModel?> findDuplicate({
    required String productId,
    required String sectorId,
    required String? batchNumber,
    required DateTime expirationDate,
  }) async {
    final db = await _db;
    final cleanBatch = batchNumber?.trim().toUpperCase() ?? '';
    final results = await db.rawQuery(
      '''
      $_joinedSelectQuery
      WHERE e.status = 'active' AND e.quantity > 0
        AND e.product_id = ? AND e.sector_id = ?
        AND IFNULL(UPPER(TRIM(e.batch_number)), '') = ?
        AND e.expiration_date = ?
      LIMIT 1
      ''',
      [
        productId,
        sectorId,
        cleanBatch,
        DateFormatter.toDbString(expirationDate),
      ],
    );
    if (results.isEmpty) return null;
    return ExpirationRecordModel.fromMap(results.first);
  }

  Future<DateTime?> getUpdatedAt(
    String id, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final rows = await db.query(
      'expiration_records',
      columns: ['updated_at'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DateTime.tryParse(rows.first['updated_at'] as String)?.toUtc();
  }

  Future<void> updateRecordQuantity(
    String recordId,
    double newQuantity, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final status = newQuantity <= 0 ? 'closed' : 'active';
    await db.update(
      'expiration_records',
      {
        'quantity': newQuantity,
        'status': status,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [recordId],
    );
  }

  Future<void> updateRecord(
    ExpirationRecordModel record, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    await db.update(
      'expiration_records',
      record.toMap(),
      where: 'id = ?',
      whereArgs: [record.id],
    );
  }

  Future<void> softDeleteRecord(
    String recordId, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    await db.update(
      'expiration_records',
      {
        'status': 'deleted',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [recordId],
    );
  }

  Future<void> deleteRecord(
    String recordId, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    await db.delete(
      'expiration_records',
      where: 'id = ?',
      whereArgs: [recordId],
    );
  }
}
