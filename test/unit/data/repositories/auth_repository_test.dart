import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/core/network/network_info.dart';
import 'package:projeto_validade/core/errors/failures.dart';
import 'package:projeto_validade/core/security/deployment_admin.dart';
import 'package:projeto_validade/core/security/password_hasher.dart';
import 'package:projeto_validade/data/datasources/local/app_database.dart';
import 'package:projeto_validade/data/datasources/local/auth_local_datasource.dart';
import 'package:projeto_validade/data/datasources/local/migrations/schema_migrations.dart';
import 'package:projeto_validade/data/datasources/local/outbox_writer.dart';
import 'package:projeto_validade/data/datasources/remote/supabase_auth_datasource.dart';
import 'package:projeto_validade/data/datasources/remote/supabase_sync_datasource.dart';
import 'package:projeto_validade/data/repositories/auth_repository_impl.dart';
import 'package:projeto_validade/domain/entities/user_role.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _OfflineNetworkInfo implements NetworkInfo {
  @override
  Future<bool> get isConnected async => false;

  @override
  Stream<bool> get onConnectivityChanged => const Stream<bool>.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('datasources remotos funcionam sem Supabase inicializado', () {
    expect(SupabaseAuthDataSource().isConfigured, isFalse);
    expect(SupabaseSyncDataSource().isConfigured, isFalse);
  });

  test('bootstrap cria admin e login aceita as mesmas credenciais', () async {
    SharedPreferences.setMockInitialValues({});
    final db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: SchemaMigrations.currentVersion,
        onConfigure: SchemaMigrations.onConfigure,
        onCreate: SchemaMigrations.onCreate,
        onUpgrade: SchemaMigrations.onUpgrade,
      ),
    );
    AppDatabase.setMockDatabase(db);
    addTearDown(db.close);

    final prefs = await SharedPreferences.getInstance();
    final repository = AuthRepositoryImpl(
      localDataSource: AuthLocalDataSource(prefs: prefs),
      outboxWriter: OutboxWriter(networkInfo: _OfflineNetworkInfo()),
      networkInfo: _OfflineNetworkInfo(),
      remoteAuth: SupabaseAuthDataSource(null),
      bootstrapPasswordHash: PasswordHasher().hash('SenhaTeste123'),
    );

    for (final (email, password) in [
      ('outro@local.test', 'SenhaTeste123'),
      (deploymentAdminEmail, 'senha-incorreta'),
    ]) {
      await expectLater(
        repository.bootstrapAdmin(
          email: email,
          fullName: 'Teste',
          password: password,
        ),
        throwsA(isA<AuthFailure>()),
      );
    }
    expect(await repository.isBootstrapRequired(), isTrue);
    expect(await repository.getCurrentUser(), isNull);

    final admin = await repository.bootstrapAdmin(
      email: ' ${deploymentAdminEmail.toUpperCase()} ',
      fullName: 'Admin Teste',
      password: 'SenhaTeste123',
    );

    expect(admin.role, UserRole.admin);
    expect(admin.fullName, deploymentAdminName);
    expect(await repository.isBootstrapRequired(), isFalse);
    await expectLater(
      repository.bootstrapAdmin(
        email: deploymentAdminEmail,
        fullName: 'Outro nome',
        password: 'SenhaTeste123',
      ),
      throwsA(isA<PermissionFailure>()),
    );
    await repository.logout();
    expect(await repository.getCurrentUser(), isNull);

    await expectLater(
      repository.login(admin.email, 'senha-incorreta'),
      throwsA(isA<AuthFailure>()),
    );
    expect(await repository.getCurrentUser(), isNull);

    await db.update(
      'users',
      {
        'password_hash': r'pbkdf2-sha256$210000$c2FsdGZpeG8=$0aiWnL9U528P9FAvqI2YwXtMgDDlcc5Qly7pbFx2Xac=',
      },
      where: 'id = ?',
      whereArgs: [admin.id],
    );
    final loggedIn = await repository.login(
      ' ${deploymentAdminEmail.toUpperCase()} ',
      'SenhaTeste123',
    );

    expect(loggedIn.id, admin.id);
    expect(loggedIn.email, deploymentAdminEmail);
    expect((await repository.getCurrentUser())?.isAdmin, isTrue);
    final row = (await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [admin.id],
    )).single;
    expect(row['password_hash'], startsWith(r'pbkdf2-sha256-v2$'));
  });
}
