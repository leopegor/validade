import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/exceptions.dart';
import '../../../core/security/password_hasher.dart';
import '../../../core/security/branch_login.dart';
import '../../models/user_model.dart';
import 'app_database.dart';

class AuthLocalDataSource {
  final AppDatabase _dbManager;
  final SharedPreferences? _prefs;
  final PasswordHasher _passwordHasher;

  AuthLocalDataSource({
    AppDatabase? dbManager,
    this._prefs,
    PasswordHasher? passwordHasher,
  }) : _dbManager = dbManager ?? AppDatabase.instance,
       _passwordHasher = passwordHasher ?? PasswordHasher();

  Future<Database> get _db => _dbManager.database;

  static const Duration sessionDuration = Duration(hours: 12);

  Future<SharedPreferences> get prefs async =>
      _prefs ?? await SharedPreferences.getInstance();

  Future<int> countUsers({DatabaseExecutor? executor}) async {
    final db = executor ?? await _db;
    final result = await db.rawQuery('SELECT COUNT(*) AS count FROM users');
    return (result.first['count'] as num?)?.toInt() ?? 0;
  }

  static const _branchLoginHintKey = 'auth_branch_login_hint';

  Future<BranchLoginHint?> readBranchLoginHint() async {
    final value = (await prefs).getString(_branchLoginHintKey);
    if (value == null) return null;
    try {
      final data = jsonDecode(value);
      if (data is! Map<String, dynamic>) return null;
      final company = data['company'];
      final branch = data['branch'];
      final email = data['email'];
      if (company is! String ||
          branch is! String ||
          email is! String ||
          email.trim().isEmpty ||
          validateBranchLoginCode(company) != null ||
          validateBranchLoginCode(branch) != null) {
        return null;
      }
      return (company: company, branch: branch, email: email);
    } on FormatException {
      return null;
    }
  }

  Future<void> rememberBranchLogin(BranchLoginHint hint) async {
    await (await prefs).setString(
      _branchLoginHintKey,
      jsonEncode({
        'company': normalizeBranchLoginCode(hint.company),
        'branch': normalizeBranchLoginCode(hint.branch),
        'email': hint.email.trim(),
      }),
    );
  }

  Future<String?> getBoundBranchId() async =>
      (await prefs).getString(boundBranchPreferenceKey);

  Future<bool> hasBoundBranch() async => await getBoundBranchId() != null;

  Future<void> clearBranchBinding() async {
    if (!await (await prefs).remove(boundBranchPreferenceKey)) {
      throw AuthException('Não foi possível trocar a filial neste aparelho.');
    }
  }

  Future<UserModel> activateBranchSession({
    required UserModel user,
    required String branchId,
    required bool acceptsLegacyDatabase,
    bool useSeparateDatabase = false,
  }) async {
    final preferences = await prefs;
    if (useSeparateDatabase) {
      await clearBranchBinding();
      await _dbManager.useBranchDatabase(
        branchId,
        useLegacy: acceptsLegacyDatabase,
      );
    }
    final boundBranch = preferences.getString(boundBranchPreferenceKey);
    if (boundBranch != null && boundBranch != branchId) {
      throw AuthException('Este banco local está vinculado a outra filial.');
    }

    final db = await _db;
    if (boundBranch == null && !acceptsLegacyDatabase && !useSeparateDatabase) {
      for (final table in [
        'users',
        'products',
        'expiration_records',
        'sync_queue',
      ]) {
        final rows = await db.query(table, columns: ['id'], limit: 1);
        if (rows.isNotEmpty) {
          throw AuthException('Use uma instalação sem dados para esta filial.');
        }
      }
    }

    await db.transaction((tx) async {
      await saveSyncedUser(user, executor: tx);
      await _createSession(tx, user.id);
    });
    if (!await preferences.setString(boundBranchPreferenceKey, branchId)) {
      throw AuthException('Não foi possível vincular a filial neste aparelho.');
    }
    return user;
  }

  Future<UserModel?> getCurrentUser() async {
    final preferences = await prefs;
    final token = preferences.getString(AppConstants.prefSessionToken);
    final expiresAtStr = preferences.getString(
      AppConstants.prefSessionExpiresAt,
    );
    if (token == null || token.isEmpty || expiresAtStr == null) return null;

    final expiresAt = DateTime.tryParse(expiresAtStr);
    if (expiresAt == null || DateTime.now().toUtc().isAfter(expiresAt)) {
      await clearCurrentUser();
      return null;
    }

    final db = await _db;
    final results = await db.query(
      'users',
      where: 'id = ? AND session_token_hash = ? AND session_expires_at = ? AND is_active = 1',
      whereArgs: [
        preferences.getString(AppConstants.prefCurrentUserId),
        sha256.convert(utf8.encode(token)).toString(),
        expiresAtStr,
      ],
      limit: 1,
    );
    if (results.isEmpty) {
      await clearCurrentUser();
      return null;
    }
    return UserModel.fromMap(results.first);
  }

  Future<void> _createSession(DatabaseExecutor db, String userId) async {
    final token = '${const Uuid().v4()}${const Uuid().v4()}';
    final expiresAt = DateTime.now()
        .toUtc()
        .add(sessionDuration)
        .toIso8601String();
    await db.update(
      'users',
      {
        'session_token_hash': sha256.convert(utf8.encode(token)).toString(),
        'session_expires_at': expiresAt,
      },
      where: 'id = ?',
      whereArgs: [userId],
    );
    final preferences = await prefs;
    await preferences.setString(AppConstants.prefCurrentUserId, userId);
    await preferences.setString(AppConstants.prefSessionToken, token);
    await preferences.setString(AppConstants.prefSessionExpiresAt, expiresAt);
  }

  Future<void> clearCurrentUser() async {
    final preferences = await prefs;
    final userId = preferences.getString(AppConstants.prefCurrentUserId);
    if (userId != null) {
      await (await _db).update(
        'users',
        {'session_token_hash': null, 'session_expires_at': null},
        where: 'id = ?',
        whereArgs: [userId],
      );
    }
    await preferences.remove(AppConstants.prefCurrentUserId);
    await preferences.remove(AppConstants.prefSessionToken);
    await preferences.remove(AppConstants.prefSessionExpiresAt);
  }

  Future<UserModel> authenticate(String email, String password) async {
    final db = await _db;
    final cleanEmail = email.trim().toLowerCase();
    final results = await db.query(
      'users',
      where: 'LOWER(email) = ?',
      whereArgs: [cleanEmail],
      limit: 1,
    );

    if (results.isEmpty) {
      throw AuthException('E-mail ou senha incorretos.');
    }

    final userMap = results.first;
    final isActive = userMap['is_active'] == 1 || userMap['is_active'] == true;
    final storedHash = userMap['password_hash'] as String?;
    if (!_passwordHasher.verify(password, storedHash)) {
      throw AuthException('E-mail ou senha incorretos.');
    }

    if (!isActive) {
      throw AuthException(
        'Esta conta de usuário foi desativada pelo administrador.',
      );
    }
    final user = UserModel.fromMap(userMap);
    await db.transaction((tx) async {
      if (_passwordHasher.needsUpgrade(storedHash)) {
        await tx.update(
          'users',
          {'password_hash': _passwordHasher.hash(password)},
          where: 'id = ? AND password_hash = ?',
          whereArgs: [user.id, storedHash],
        );
      }
      await _createSession(tx, user.id);
    });
    return user;
  }

  Future<List<UserModel>> getAllUsers() async {
    final db = await _db;
    final results = await db.query('users', orderBy: 'full_name ASC');
    return results.map((m) => UserModel.fromMap(m)).toList();
  }

  Future<DateTime?> getUpdatedAt(
    String id, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final rows = await db.query(
      'users',
      columns: ['updated_at'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DateTime.tryParse(rows.first['updated_at'] as String)?.toUtc();
  }

  Future<UserModel?> getUserByEmail(
    String email, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final results = await db.query(
      'users',
      where: 'LOWER(email) = ?',
      whereArgs: [email.trim().toLowerCase()],
      limit: 1,
    );
    if (results.isEmpty) return null;
    return UserModel.fromMap(results.first);
  }

  Future<UserModel> insertUser(
    UserModel user,
    String password, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final duplicate = await getUserByEmail(user.email, executor: db);
    if (duplicate != null) {
      throw AuthException('Já existe um usuário cadastrado com este e-mail.');
    }
    final map = user.toMap();
    map['password_hash'] = _passwordHasher.hash(password);
    await db.insert('users', map, conflictAlgorithm: ConflictAlgorithm.abort);
    return user;
  }

  Future<UserModel> saveSyncedUser(
    UserModel user, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    final values = user.toMap();
    final count = await db.update(
      'users',
      values,
      where: 'id = ?',
      whereArgs: [user.id],
    );
    if (count == 0) await db.insert('users', values);
    return user;
  }

  Future<UserModel> updateUser(
    UserModel user, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    await db.update(
      'users',
      user.toMap(),
      where: 'id = ?',
      whereArgs: [user.id],
    );
    return user;
  }

  Future<void> changePassword(
    String userId,
    String currentPassword,
    String newPassword,
  ) async {
    final db = await _db;
    final results = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (results.isEmpty) throw AuthException('Usuário não encontrado.');
    if (!_passwordHasher.verify(
      currentPassword,
      results.first['password_hash'] as String?,
    )) {
      throw AuthException('Senha atual incorreta.');
    }
    await db.update(
      'users',
      {
        'password_hash': _passwordHasher.hash(newPassword),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [userId],
    );
    await clearCurrentUser();
  }

  Future<String> resetPasswordByAdmin(String userId) async {
    final temporaryPassword =
        'tmp${const Uuid().v4().replaceAll('-', '').substring(0, 12)}A!';
    await setPassword(userId, temporaryPassword);
    return temporaryPassword;
  }

  Future<void> setPassword(String userId, String password) async {
    final db = await _db;
    await db.update(
      'users',
      {
        'password_hash': _passwordHasher.hash(password),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [userId],
    );
  }

  Future<void> setUserActiveStatus(
    String userId,
    bool isActive, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _db;
    await db.update(
      'users',
      {
        'is_active': isActive ? 1 : 0,
        'session_token_hash': null,
        'session_expires_at': null,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [userId],
    );
  }
}
