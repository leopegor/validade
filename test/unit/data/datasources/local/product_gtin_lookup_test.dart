import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:projeto_validade/data/datasources/local/app_database.dart';
import 'package:projeto_validade/data/datasources/local/migrations/schema_migrations.dart';
import 'package:projeto_validade/data/datasources/local/product_local_datasource.dart';
import 'package:projeto_validade/data/datasources/remote/brazilian_retail_catalog.dart';
import 'package:projeto_validade/data/datasources/remote/open_food_facts_api.dart';
import 'package:projeto_validade/data/datasources/remote/oscbr_gtin_api.dart';
import 'package:projeto_validade/data/models/product_model.dart';
import 'package:projeto_validade/data/repositories/product_repository_impl.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reusa o cadastro local por GTIN equivalente e não consulta códigos internos', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: SchemaMigrations.currentVersion,
        onConfigure: SchemaMigrations.onConfigure,
        onCreate: SchemaMigrations.onCreate,
      ),
    );
    addTearDown(db.close);
    AppDatabase.setMockDatabase(db);
    final local = ProductLocalDataSource();
    final now = DateTime.utc(2026);
    await local.saveProduct(
      ProductModel(
        id: 'lata',
        gtin: '7894900010039',
        name: 'Refrigerante 350 ml',
        createdAt: now,
        updatedAt: now,
      ),
    );

    final http = MockClient(
      (_) async => fail('A consulta deveria permanecer local.'),
    );
    final repository = ProductRepositoryImpl(
      localDataSource: local,
      oscbrGtinApi: OscbrGtinApi(http, 'test'),
      retailCatalog: BrazilianRetailCatalog(http),
      openFoodFactsApi: OpenFoodFactsApi(http),
    );

    final product = await repository.searchExternalProduct('07894900010039');
    expect(product?.id, 'lata');
    expect(product?.name, 'Refrigerante 350 ml');
    expect(await repository.searchExternalProduct('2001234005005'), isNull);
    expect(await local.getProductByGtin('17894900010036'), isNull);
  });
}
