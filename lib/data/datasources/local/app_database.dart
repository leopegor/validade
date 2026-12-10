import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'migrations/schema_migrations.dart';

class AppDatabase {
  static const String databaseName = 'validade_supermercado.db';
  static AppDatabase? _instance;
  static const _activeDatabaseKey = 'validade_active_database_v2';
  static final _branchIdPattern = RegExp(
    r'^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$',
  );
  Database? _db;
  Future<Database>? _opening;
  String _databaseName = databaseName;

  AppDatabase._();

  static AppDatabase get instance => _instance ??= AppDatabase._();

  /// Permite injetar uma instância de banco (útil para testes com FFI em memória)
  static void setMockDatabase(Database mockDb) {
    _instance = AppDatabase._();
    _instance!._db = mockDb;
  }

  Future<Database> get database async {
    if (_db != null) return _db!;
    final opening = _opening ??= _initDatabase(_databaseName);
    try {
      return _db = await opening;
    } finally {
      if (identical(_opening, opening)) _opening = null;
    }
  }

  Future<void> restoreSelectedDatabase() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_activeDatabaseKey);
    _databaseName = id != null && _branchIdPattern.hasMatch(id)
        ? 'validade_filial_v2_$id.db'
        : databaseName;
  }

  Future<void> useBranchDatabase(
    String branchId, {
    required bool useLegacy,
  }) async {
    if (!_branchIdPattern.hasMatch(branchId)) {
      throw ArgumentError('Identificador de filial inválido.');
    }
    final targetName = useLegacy
        ? databaseName
        : 'validade_filial_v2_$branchId.db';
    if (_databaseName == targetName) return;
    await close();
    final prefs = await SharedPreferences.getInstance();
    final saved = useLegacy
        ? await prefs.remove(_activeDatabaseKey)
        : await prefs.setString(_activeDatabaseKey, branchId);
    if (!saved) {
      throw StateError('Não foi possível selecionar o banco da filial.');
    }
    _databaseName = targetName;
  }

  Future<Database> _initDatabase(String name) async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, name);

    return await openDatabase(
      path,
      version: SchemaMigrations.currentVersion,
      onConfigure: SchemaMigrations.onConfigure,
      onCreate: (db, version) async {
        await SchemaMigrations.onCreate(db, version);
        if (name != databaseName) {
          // A filial nova começa com os cadastros vindos do Supabase.
          await db.delete('alert_configurations');
          await db.delete('app_configurations');
          await db.delete('sectors');
        }
      },
      onUpgrade: SchemaMigrations.onUpgrade,
    );
  }

  Future<void> close() async {
    final opening = _opening;
    if (opening != null) await opening;

    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
    }
  }
}
