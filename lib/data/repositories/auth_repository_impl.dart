import 'dart:async';

import 'package:uuid/uuid.dart';

import '../../core/errors/exceptions.dart';
import '../../core/errors/failures.dart';
import '../../core/network/network_info.dart';
import '../../core/security/first_access.dart';
import '../../core/security/branch_login.dart';
import '../../core/utils/email_validation.dart';
import '../../domain/entities/branch_login_choice.dart';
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

  AuthRepositoryImpl({
    AuthLocalDataSource? localDataSource,
    OutboxWriter? outboxWriter,
    this._currentUserProvider,
    NetworkInfo? networkInfo,
    SupabaseAuthDataSource? remoteAuth,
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
  Future<bool> isFirstAccessRequired() async =>
      !branchLoginEnabled && await _localDataSource.countUsers() == 0;

  @override
  Future<User> registerFirstUser({
    required String pin,
    required String email,
    required String fullName,
    required String password,
  }) async {
    if (branchLoginEnabled) {
      throw const PermissionFailure(
        'O primeiro acesso é provisionado pela administração.',
      );
    }
    if (await _localDataSource.countUsers() > 0) {
      throw const PermissionFailure(
        'O sistema já foi inicializado. Entre com sua conta.',
      );
    }
    if (pin.trim() != firstAccessPin) {
      throw const AuthFailure('PIN de primeiro acesso inválido.');
    }
    _validateAccountData(email: email, fullName: fullName, password: password);
    final cleanEmail = email.trim().toLowerCase();
    String remoteId;
    try {
      remoteId = await _provisionRemoteAccount(
        email: cleanEmail,
        password: password,
        fullName: fullName.trim(),
      );
    } catch (_) {
      remoteId = const Uuid().v4();
    }
    final now = DateTime.now().toUtc();
    final admin = UserModel(
      id: remoteId,
      email: cleanEmail,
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
    if (branchLoginEnabled &&
        _remoteAuth.isAuthenticated &&
        !await _localDataSource.hasBoundBranch()) {
      final master = await _readMaster();
      if (master != null) return master;
    }
    if (branchLoginEnabled && !await _localDataSource.hasBoundBranch()) {
      await _clearRemoteSession();
      await _localDataSource.clearCurrentUser();
      return null;
    }
    final user = await _localDataSource.getCurrentUser();
    if (_remoteAuth.isAuthenticated && _remoteAuth.currentUserId != user?.id) {
      await _clearRemoteSession();
    } else if (branchLoginEnabled &&
        user != null &&
        _remoteAuth.isAuthenticated) {
      if (await _networkInfo.isConnected) {
        final localBranch = await _localDataSource.getBoundBranchId();
        var sessionRevoked = false;
        try {
          final remoteBranch = await _remoteAuth.getCurrentLoginBranchId();
          sessionRevoked = remoteBranch != localBranch;
        } on Exception {
          // A sessão offline continua disponível se o servidor não responder.
        }
        if (sessionRevoked) {
          await logout();
          return null;
        }
      }
      await _restoreBranchLoginHint(user);
    }
    return user;
  }

  Future<User?> _readMaster() async {
    final account = await _remoteAuth.getMasterAccount();
    if (account == null) return null;
    final now = DateTime.now();
    return User(
      id: account.id,
      email: account.email,
      fullName: 'Administração central',
      role: UserRole.admin,
      isMaster: true,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> _restoreBranchLoginHint(User user) async {
    try {
      if (await _localDataSource.readBranchLoginHint() != null) return;
      final branchId = await _localDataSource.getBoundBranchId();
      if (branchId == null) return;
      final codes = await _remoteAuth
          .getBranchLoginCodes(branchId)
          .timeout(const Duration(seconds: 2));
      if (codes != null && _remoteAuth.currentUserId == user.id) {
        await _rememberBranchLogin((
          company: codes.company,
          branch: codes.branch,
          email: user.email,
        ));
      }
    } on Exception {
      // A sessão pode continuar quando os dados de conveniência não carregam.
    }
  }

  Future<void> _rememberBranchLogin(BranchLoginHint hint) async {
    try {
      await _localDataSource.rememberBranchLogin(hint);
    } on Exception {
      // Uma falha em preferências não invalida um login confirmado.
    }
  }

  @override
  Future<List<BranchLoginChoice>> beginBranchLogin(
    String email,
    String password,
  ) async {
    final address = email.trim().toLowerCase();
    if (!isValidEmail(address) || password.isEmpty) {
      throw const ValidationFailure('Informe um e-mail válido e a senha.');
    }
    if (!_remoteAuth.isConfigured || !await _networkInfo.isConnected) {
      throw const AuthFailure('Conecte-se à internet para entrar.');
    }

    await logout();
    try {
      await _localDataSource.clearBranchBinding();
      await _remoteAuth.signIn(address, password);
      if (await _readMaster() != null) return const [];
      final choices = await _remoteAuth.getBranchLoginChoices();
      if (choices.isEmpty) {
        throw const PermissionFailure(
          'Sua conta não tem acesso a nenhuma filial ativa.',
        );
      }
      return choices;
    } on Failure {
      await logout();
      rethrow;
    } catch (_) {
      await logout();
      throw const AuthFailure(
        'Não foi possível entrar. Confira o e-mail e a senha.',
      );
    }
  }

  @override
  Future<({String? currentBranchId, List<BranchLoginChoice> branches})>
  getBranchSwitchOptions() async {
    if (!_remoteAuth.isAuthenticated) {
      throw const AuthFailure('Entre novamente para consultar suas filiais.');
    }
    final accountId = _remoteAuth.currentUserId;
    final branchId = await _localDataSource.getBoundBranchId();
    final branches = await _remoteAuth.getBranchLoginChoices();
    if (_remoteAuth.currentUserId != accountId) {
      throw const AuthFailure('A sessão foi encerrada.');
    }
    return (currentBranchId: branchId, branches: branches);
  }

  @override
  Future<User> selectLoginBranch(BranchLoginChoice branch) async {
    try {
      final result = await _remoteAuth
          .selectLoginBranch(branch.id)
          .timeout(branchRequestTimeout);
      await _localDataSource.clearCurrentUser();
      final user = await _localDataSource.activateBranchSession(
        user: UserModel.fromMap(result.profile),
        branchId: result.branchId,
        acceptsLegacyDatabase: result.acceptsLegacyDatabase,
        useSeparateDatabase: true,
      );
      await _rememberBranchLogin((
        company: branch.companyCode,
        branch: branch.branchCode,
        email: user.email,
      ));
      return user;
    } on TimeoutException {
      await logout();
      throw const AuthFailure(
        'O Supabase demorou para trocar de filial. Entre novamente.',
      );
    } catch (_) {
      await logout();
      throw const AuthFailure('Não foi possível entrar na filial selecionada.');
    }
  }

  @override
  Future<User> login(
    String email,
    String password, {
    String? company,
    String? branch,
  }) async {
    if (email.trim().isEmpty || password.isEmpty) {
      throw const ValidationFailure('Informe o e-mail e a senha.');
    }
    if (!isValidEmail(email)) {
      throw const ValidationFailure('Informe um e-mail válido.');
    }
    if (branchLoginEnabled) {
      _validateBranchCredentials(company, branch);
      if (!_remoteAuth.isConfigured || !await _networkInfo.isConnected) {
        throw const AuthFailure('Conecte-se à internet para entrar na filial.');
      }
      await logout();
      final hint = (
        company: normalizeBranchLoginCode(company!),
        branch: normalizeBranchLoginCode(branch!),
        email: email.trim().toLowerCase(),
      );
      try {
        final result = await _remoteAuth.signInToBranch(
          company: hint.company,
          branch: hint.branch,
          email: hint.email,
          password: password,
        );
        final user = await _localDataSource.activateBranchSession(
          user: UserModel.fromMap(result.profile),
          branchId: result.branchId,
          acceptsLegacyDatabase: result.acceptsLegacyDatabase,
        );
        await _rememberBranchLogin(hint);
        return user;
      } on AuthException catch (e) {
        await logout();
        throw AuthFailure(e.message);
      } catch (_) {
        await logout();
        throw const AuthFailure(
          'Confira a empresa, a filial, o e-mail e a senha.',
        );
      }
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
      await _remoteAuth.signOut().timeout(branchRequestTimeout);
    } catch (_) {
      // A sessão local é encerrada mesmo se o servidor estiver indisponível.
    }
  }

  @override
  Future<void> resetPassword(
    String email, {
    String? company,
    String? branch,
  }) async {
    final clean = email.trim().toLowerCase();
    if (!isValidEmail(clean)) {
      throw const ValidationFailure('Informe um e-mail válido.');
    }
    if (!_remoteAuth.isConfigured || !await _networkInfo.isConnected) {
      throw const AuthFailure(
        'A redefinição por e-mail exige conexão e backend configurado. Solicite uma senha temporária ao administrador.',
      );
    }
    if (branchLoginEnabled) _validateBranchCredentials(company, branch);
    try {
      if (branchLoginEnabled) {
        await _remoteAuth.requestBranchPasswordReset(
          company: normalizeBranchLoginCode(company!),
          branch: normalizeBranchLoginCode(branch!),
          email: clean,
        );
      } else {
        await _remoteAuth.resetPassword(clean);
      }
    } catch (_) {
      throw const ServerFailure(
        'Não foi possível enviar o e-mail de redefinição. Tente novamente mais tarde.',
      );
    }
  }

  void _validateBranchCredentials(String? company, String? branch) {
    if (validateBranchLoginCode(company) != null ||
        validateBranchLoginCode(branch) != null) {
      throw const ValidationFailure(
        'Informe os códigos da empresa e da filial.',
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
    if (branchLoginEnabled) {
      throw const PermissionFailure(
        'Use o provisionamento de contas da filial.',
      );
    }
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
