import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/data/datasources/local/migrations/schema_migrations.dart';
import 'package:projeto_validade/data/datasources/local/product_local_datasource.dart';
import 'package:projeto_validade/data/datasources/local/sector_local_datasource.dart';
import 'package:projeto_validade/data/models/product_model.dart';
import 'package:projeto_validade/data/models/sector_model.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('atualizar setor e produto preserva os vínculos do lote', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: SchemaMigrations.currentVersion,
        onConfigure: SchemaMigrations.onConfigure,
        onCreate: SchemaMigrations.onCreate,
      ),
    );
    addTearDown(db.close);
    final now = DateTime.utc(2026);
    final dates = {
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    };
    final sector = SectorModel(
      id: 's',
      name: 'Setor',
      createdAt: now,
      updatedAt: now,
    );
    final product = ProductModel(
      id: 'p',
      gtin: '123',
      name: 'Produto',
      primarySectorId: 's',
      createdAt: now,
      updatedAt: now,
    );
    await db.transaction((tx) async {
      await SectorLocalDataSource().saveSector(sector, executor: tx);
      await ProductLocalDataSource().saveProduct(product, executor: tx);
      await tx.insert('users', {
        'id': 'u',
        'full_name': 'Teste',
        'email': 'u@example.test',
        'role': 'employee',
        ...dates,
      });
      await tx.insert('expiration_records', {
        'id': 'r',
        'user_id': 'u',
        'sector_id': 's',
        'product_id': 'p',
        'expiration_date': '2026-12-31',
        'quantity': 4,
        ...dates,
      });
      await ProductLocalDataSource().saveProduct(product, executor: tx);
      await SectorLocalDataSource().saveSector(sector, executor: tx);
      expect((await tx.query('products')).single['primary_sector_id'], 's');
      expect((await tx.query('expiration_records')).single['quantity'], 4);
      expect(
        await ProductLocalDataSource().getUpdatedAt('p', executor: tx),
        now,
      );
    });
  });
}
