import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'migrations/schema_migrations.dart';

class AppDatabase {
  static const String databaseName = 'validade_supermercado.db';
  static AppDatabase? _instance;
  Database? _db;

  AppDatabase._();

  static AppDatabase get instance => _instance ??= AppDatabase._();

  /// Permite injetar uma instância de banco (útil para testes com FFI em memória)
  static void setMockDatabase(Database mockDb) {
    _instance = AppDatabase._();
    _instance!._db = mockDb;
  }

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDatabase();
    return _db!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, databaseName);

    return await openDatabase(
      path,
      version: SchemaMigrations.currentVersion,
      onConfigure: SchemaMigrations.onConfigure,
      onCreate: SchemaMigrations.onCreate,
      onUpgrade: SchemaMigrations.onUpgrade,
    );
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
    }
  }
}
