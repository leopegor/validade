import 'package:sqflite/sqflite.dart';

import '../../models/product_model.dart';
import '../../../core/utils/barcode_validator.dart';
import 'app_database.dart';

class ProductLocalDataSource {
  final AppDatabase _dbManager;

  ProductLocalDataSource([AppDatabase? dbManager])
    : _dbManager = dbManager ?? AppDatabase.instance;

  Future<Database> get _db => _dbManager.database;

  Future<List<ProductModel>> getProducts({
    String? query,
    String? sectorId,
    bool includeInactive = false,
  }) async {
    final db = await _db;
    final whereClauses = <String>[];
    final whereArgs = <dynamic>[];

    if (!includeInactive) {
      whereClauses.add('is_active = 1');
    }

    if (sectorId != null && sectorId.isNotEmpty) {
      whereClauses.add('primary_sector_id = ?');
      whereArgs.add(sectorId);
    }

    if (query != null && query.trim().isNotEmpty) {
      final q = '%${query.trim()}%';
      whereClauses.add('(name LIKE ? OR brand LIKE ? OR gtin LIKE ?)');
      whereArgs.addAll([q, q, q]);
    }

    final whereString = whereClauses.isNotEmpty
        ? whereClauses.join(' AND ')
        : null;

    final results = await db.query(
      'products',
      where: whereString,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      orderBy: 'name ASC',
    );

    return results.map((m) => ProductModel.fromMap(m)).toList();
  }

  Future<ProductModel?> getProductById(String id) async {
    final db = await _db;
    final results = await db.query(
      'products',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (results.isEmpty) return null;
    return ProductModel.fromMap(results.first);
  }

  Future<ProductModel?> getProductByGtin(String gtin) async {
    final db = await _db;
    final codes = BarcodeValidator.equivalentCodes(gtin);
    final placeholders = List.filled(codes.length, '?').join(', ');
    final results = await db.rawQuery(
      'SELECT * FROM products WHERE gtin IN ($placeholders) '
      'ORDER BY CASE WHEN gtin = ? THEN 0 ELSE 1 END, gtin LIMIT 1',
      [...codes, codes.first],
    );
    if (results.isEmpty) return null;
    return ProductModel.fromMap(results.first);
  }

  Future<ProductModel> saveProduct(
    ProductModel product, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final values = product.toMap();
    final count = await db.update(
      'products',
      values,
      where: 'id = ?',
      whereArgs: [product.id],
    );
    if (count == 0) await db.insert('products', values);
    return product;
  }

  Future<DateTime?> getUpdatedAt(
    String id, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final rows = await db.query(
      'products',
      columns: ['updated_at'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DateTime.tryParse(rows.first['updated_at'] as String)?.toUtc();
  }

  Future<void> setProductActiveStatus(
    String productId,
    bool isActive, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    await db.update(
      'products',
      {
        'is_active': isActive ? 1 : 0,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [productId],
    );
  }

  Future<void> deleteProduct(
    String productId, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    await db.delete('products', where: 'id = ?', whereArgs: [productId]);
  }
}
