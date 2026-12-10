import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/core/network/network_info.dart';
import 'package:projeto_validade/core/errors/failures.dart';
import 'package:projeto_validade/core/errors/exceptions.dart';
import 'package:projeto_validade/data/models/user_model.dart';
import 'package:projeto_validade/core/security/first_access.dart';
import 'package:projeto_validade/core/security/branch_login.dart';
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

class _OnlineNetworkInfo extends _OfflineNetworkInfo {
  @override
  Future<bool> get isConnected async => true;
}

class _RevokedBranchAuth extends SupabaseAuthDataSource {
  bool signedOut = false;

  @override
  bool get isAuthenticated => !signedOut;

  @override
  String? get currentUserId => signedOut ? null : 'first';

  @override
  Future<String?> getCurrentLoginBranchId() async => null;

  @override
  Future<void> signOut() async => signedOut = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('datasources remotos funcionam sem Supabase inicializado', () {
    expect(SupabaseAuthDataSource().isConfigured, isFalse);
    expect(SupabaseSyncDataSource().isConfigured, isFalse);
  });

  test('o banco local vinculado rejeita a sessão de outra filial', () async {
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

    final dataSource = AuthLocalDataSource(
      prefs: await SharedPreferences.getInstance(),
    );
    final now = DateTime.utc(2026);
    final first = UserModel(
      id: 'first',
      email: 'same@example.com',
      fullName: 'Primeira conta',
      role: UserRole.employee,
      createdAt: now,
      updatedAt: now,
    );
    final second = UserModel(
      id: 'second',
      email: first.email,
      fullName: 'Segunda conta',
      role: UserRole.employee,
      createdAt: now,
      updatedAt: now,
    );
    await dataSource.activateBranchSession(
      user: first,
      branchId: 'tronca',
      acceptsLegacyDatabase: false,
    );
    await dataSource.clearCurrentUser();
    await expectLater(
      dataSource.activateBranchSession(
        user: second,
        branchId: 'other-branch',
        acceptsLegacyDatabase: false,
      ),
      throwsA(isA<AuthException>()),
    );
    expect(await dataSource.getCurrentUser(), isNull);
    expect((await dataSource.getAllUsers()).single.id, first.id);

    if (branchLoginEnabled) {
      await dataSource.activateBranchSession(
        user: first,
        branchId: 'tronca',
        acceptsLegacyDatabase: false,
      );
      final remote = _RevokedBranchAuth();
      final repository = AuthRepositoryImpl(
        localDataSource: dataSource,
        outboxWriter: OutboxWriter(networkInfo: _OnlineNetworkInfo()),
        networkInfo: _OnlineNetworkInfo(),
        remoteAuth: remote,
      );
      expect(await repository.getCurrentUser(), isNull);
      expect(remote.signedOut, isTrue);
      expect(await dataSource.getCurrentUser(), isNull);
    }
  });

  test(
    'primeiro acesso cria admin e login aceita as mesmas credenciais',
    () async {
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
      );

      await expectLater(
        repository.registerFirstUser(
          pin: '00000000',
          email: 'admin@local.test',
          fullName: 'Administrador',
          password: 'SenhaTeste123',
        ),
        throwsA(isA<AuthFailure>()),
      );
      expect(await repository.isFirstAccessRequired(), isTrue);
      expect(await repository.getCurrentUser(), isNull);

      final admin = await repository.registerFirstUser(
        pin: firstAccessPin,
        email: ' Admin@Local.Test ',
        fullName: 'Admin Teste',
        password: 'SenhaTeste123',
      );

      expect(admin.role, UserRole.admin);
      expect(admin.email, 'admin@local.test');
      expect(admin.fullName, 'Admin Teste');
      expect(await repository.isFirstAccessRequired(), isFalse);
      await expectLater(
        repository.registerFirstUser(
          pin: firstAccessPin,
          email: 'outro@local.test',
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
        ' Admin@Local.Test ',
        'SenhaTeste123',
      );

      expect(loggedIn.id, admin.id);
      expect(loggedIn.email, 'admin@local.test');
      expect((await repository.getCurrentUser())?.isAdmin, isTrue);
      final row = (await db.query(
        'users',
        where: 'id = ?',
        whereArgs: [admin.id],
      )).single;
      expect(row['password_hash'], startsWith(r'pbkdf2-sha256-v2$'));
    },
    skip: branchLoginEnabled,
  );
}
