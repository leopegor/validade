import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/exceptions.dart';
import '../../../core/security/password_hasher.dart';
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
    final db = await _db;
    final preferences = await prefs;
    final userId = preferences.getString(AppConstants.prefCurrentUserId);
    if (userId != null) {
      await db.update(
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
