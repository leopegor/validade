import 'package:uuid/uuid.dart';

import '../../core/errors/exceptions.dart';
import '../../core/errors/failures.dart';
import '../../core/network/network_info.dart';
import '../../core/security/deployment_admin.dart';
import '../../core/security/password_hasher.dart';
import '../../core/utils/email_validation.dart';
import '../../domain/entities/user.dart';
import '../../domain/entities/user_role.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/local/auth_local_datasource.dart';
import '../datasources/local/outbox_writer.dart';
import '../datasources/remote/supabase_auth_datasource.dart';
import '../models/user_model.dart';

class AuthRepositoryImpl implements AuthRepository {
  final AuthLocalDataSource _localDataSource;
  final OutboxWriter _outboxWriter;
  final NetworkInfo _networkInfo;
  final SupabaseAuthDataSource _remoteAuth;
  final Future<User?> Function()? _currentUserProvider;
  final String bootstrapPasswordHash;

  AuthRepositoryImpl({
    AuthLocalDataSource? localDataSource,
    OutboxWriter? outboxWriter,
    this._currentUserProvider,
    NetworkInfo? networkInfo,
    SupabaseAuthDataSource? remoteAuth,
    this.bootstrapPasswordHash = deploymentAdminPasswordHash,
  }) : _localDataSource = localDataSource ?? AuthLocalDataSource(),
       _outboxWriter = outboxWriter ?? OutboxWriter(),
       _networkInfo = networkInfo ?? NetworkInfoImpl(),
       _remoteAuth = remoteAuth ?? SupabaseAuthDataSource();

  Future<User?> _currentUser() =>
      _currentUserProvider?.call() ?? _localDataSource.getCurrentUser();

  Future<void> _requireAdmin() async {
    final user = await _currentUser();
    if (user == null || !user.isAdmin || !user.isActive) {
      throw const PermissionFailure(
        'Apenas administradores podem realizar esta ação.',
      );
    }
  }

  @override
  Future<bool> isBootstrapRequired() =>
      _localDataSource.countUsers().then((count) => count == 0);

  @override
  Future<User> bootstrapAdmin({
    required String email,
    required String fullName,
    required String password,
  }) async {
    if (await _localDataSource.countUsers() > 0) {
      throw const PermissionFailure(
        'O sistema já foi inicializado. Entre com sua conta.',
      );
    }
    if (email.trim().toLowerCase() != deploymentAdminEmail ||
        !PasswordHasher().verify(password, bootstrapPasswordHash)) {
      throw const AuthFailure('E-mail ou senha incorretos.');
    }
    email = deploymentAdminEmail;
    fullName = deploymentAdminName;
    final now = DateTime.now().toUtc();
    String remoteId;
    try {
      remoteId = await _provisionRemoteAccount(
        email: email,
        password: password,
        fullName: fullName,
      );
    } catch (_) {
      remoteId = const Uuid().v4();
    }
    final admin = UserModel(
      id: remoteId,
      email: email.trim().toLowerCase(),
      fullName: fullName.trim(),
      role: UserRole.admin,
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );
    try {
      final saved = await _outboxWriter.write(
        entityName: 'users',
        entityId: admin.id,
        operation: 'INSERT',
        payload: admin.toMap(),
        action: (tx) async {
          if (await _localDataSource.countUsers(executor: tx) > 0) {
            throw const PermissionFailure(
              'O sistema já foi inicializado. Entre com sua conta.',
            );
          }
          return _localDataSource.insertUser(admin, password, executor: tx);
        },
      );
      return await _localDataSource.authenticate(saved.email, password);
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    }
  }

  @override
  Future<User?> getCurrentUser() async {
    final user = await _localDataSource.getCurrentUser();
    if (_remoteAuth.isAuthenticated && _remoteAuth.currentUserId != user?.id) {
      await _clearRemoteSession();
    }
    return user;
  }

  @override
  Future<User> login(String email, String password) async {
    if (email.trim().isEmpty || password.isEmpty) {
      throw const ValidationFailure('Informe o e-mail e a senha.');
    }
    if (!isValidEmail(email)) {
      throw const ValidationFailure('Informe um e-mail válido.');
    }
    try {
      final user = await _localDataSource.authenticate(email, password);
      if (_remoteAuth.isConfigured && await _networkInfo.isConnected) {
        try {
          await _remoteAuth.signIn(user.email, password);
        } catch (_) {
          await _clearRemoteSession();
        }
      }
      if (_remoteAuth.isAuthenticated && _remoteAuth.currentUserId != user.id) {
        await _clearRemoteSession();
      }
      return user;
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    } on Failure {
      rethrow;
    } catch (e) {
      throw AuthFailure('Erro ao autenticar. Tente novamente.');
    }
  }

  @override
  Future<void> logout() async {
    await _clearRemoteSession();
    await _localDataSource.clearCurrentUser();
  }

  Future<void> _clearRemoteSession() async {
    try {
      await _remoteAuth.signOut();
    } catch (_) {
      // A sessão local é encerrada mesmo se o servidor estiver indisponível.
    }
  }

  @override
  Future<void> resetPassword(String email) async {
    final clean = email.trim().toLowerCase();
    if (!isValidEmail(clean)) {
      throw const ValidationFailure('Informe um e-mail válido.');
    }
    if (!_remoteAuth.isConfigured || !await _networkInfo.isConnected) {
      throw const AuthFailure(
        'A redefinição por e-mail exige conexão e backend configurado. Solicite uma senha temporária ao administrador.',
      );
    }
    try {
      await _remoteAuth.resetPassword(clean);
    } catch (_) {
      throw const ServerFailure(
        'Não foi possível enviar o e-mail de redefinição. Tente novamente mais tarde.',
      );
    }
  }

  @override
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    final user = await _currentUser();
    if (user == null) {
      throw const AuthFailure('Sua sessão expirou. Entre novamente.');
    }
    _validatePassword(newPassword);
    try {
      await _localDataSource.changePassword(
        user.id,
        currentPassword,
        newPassword,
      );
      if (_remoteAuth.isConfigured &&
          await _networkInfo.isConnected &&
          _remoteAuth.isAuthenticated) {
        await _remoteAuth.updatePassword(newPassword);
      } else {
        await _outboxWriter.write(
          entityName: 'users',
          entityId: user.id,
          operation: 'UPDATE',
          payload: {
            'id': user.id,
            'password_changed_locally': true,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          action: (tx) async {},
        );
      }
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    }
  }

  @override
  Future<String?> adminResetPassword(String userId) async {
    await _requireAdmin();
    final user = (await _localDataSource.getAllUsers())
        .where((u) => u.id == userId)
        .toList();
    if (user.isEmpty) throw const NotFoundFailure('Usuário não encontrado.');
    if (_remoteAuth.isConfigured && await _networkInfo.isConnected) {
      try {
        await _remoteAuth.resetPassword(user.first.email);
        return null;
      } catch (_) {
        throw const ServerFailure(
          'Não foi possível enviar o e-mail de redefinição.',
        );
      }
    }
    return _localDataSource.resetPasswordByAdmin(userId);
  }

  @override
  Future<List<User>> getAllUsers() async {
    await _requireAdmin();
    return _localDataSource.getAllUsers();
  }

  @override
  Future<User> createUser({
    required String email,
    required String fullName,
    required String password,
    required String role,
  }) async {
    await _requireAdmin();
    _validateAccountData(email: email, fullName: fullName, password: password);
    final cleanEmail = email.trim().toLowerCase();
    if (await _localDataSource.getUserByEmail(cleanEmail) != null) {
      throw const ValidationFailure(
        'Já existe um usuário cadastrado com este e-mail.',
      );
    }
    String userId = const Uuid().v4();
    if (_remoteAuth.isConfigured && await _networkInfo.isConnected) {
      try {
        final remoteId = await _provisionRemoteAccount(
          email: cleanEmail,
          password: password,
          fullName: fullName.trim(),
        );
        if (remoteId.isNotEmpty) userId = remoteId;
      } catch (_) {
        throw const ServerFailure(
          'Não foi possível criar a conta no servidor. Verifique se o e-mail já está em uso.',
        );
      }
    }

    final now = DateTime.now().toUtc();
    final user = UserModel(
      id: userId,
      email: cleanEmail,
      fullName: fullName.trim(),
      role: UserRole.fromCode(role),
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );
    try {
      return await _outboxWriter.write(
        entityName: 'users',
        entityId: user.id,
        operation: 'INSERT',
        payload: user.toMap(),
        action: (tx) =>
            _localDataSource.insertUser(user, password, executor: tx),
      );
    } on AuthException catch (e) {
      throw ValidationFailure(e.message);
    }
  }

  @override
  Future<User> updateUser(User user) async {
    await _requireAdmin();
    final userModel = UserModel.fromEntity(
      user.copyWith(updatedAt: DateTime.now().toUtc()),
    );
    return _outboxWriter.write(
      entityName: 'users',
      entityId: userModel.id,
      operation: 'UPDATE',
      payload: userModel.toMap(),
      action: (tx) => _localDataSource.updateUser(userModel, executor: tx),
    );
  }

  @override
  Future<void> setUserActiveStatus(String userId, bool isActive) async {
    await _requireAdmin();
    final user = (await _localDataSource.getAllUsers())
        .where((u) => u.id == userId)
        .toList();
    if (user.isEmpty) throw const NotFoundFailure('Usuário não encontrado.');
    final current = await _currentUser();
    if (current?.id == userId && !isActive) {
      throw const ValidationFailure(
        'Não é possível desativar a sua própria conta.',
      );
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await _outboxWriter.write(
      entityName: 'users',
      entityId: userId,
      operation: 'UPDATE',
      payload: {'id': userId, 'is_active': isActive ? 1 : 0, 'updated_at': now},
      action: (tx) =>
          _localDataSource.setUserActiveStatus(userId, isActive, executor: tx),
    );
  }

  Future<String> _provisionRemoteAccount({
    required String email,
    required String password,
    required String fullName,
  }) async {
    if (!_remoteAuth.isConfigured || !await _networkInfo.isConnected) {
      return const Uuid().v4();
    }
    return await _remoteAuth.signUpAndGetUserId(email, password, fullName) ??
        const Uuid().v4();
  }

  void _validateAccountData({
    required String email,
    required String fullName,
    required String password,
  }) {
    if (!isValidEmail(email)) {
      throw const ValidationFailure('E-mail inválido.');
    }
    if (fullName.trim().isEmpty) {
      throw const ValidationFailure('Nome completo é obrigatório.');
    }
    _validatePassword(password);
  }

  void _validatePassword(String password) {
    if (password.length < 8) {
      throw const ValidationFailure('A senha deve ter no mínimo 8 caracteres.');
    }
  }
}
