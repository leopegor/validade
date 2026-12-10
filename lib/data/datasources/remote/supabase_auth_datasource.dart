import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/security/branch_login.dart';
import '../../../domain/entities/branch_login_choice.dart';

class SupabaseAuthDataSource {
  final SupabaseClient? _client;

  SupabaseAuthDataSource([SupabaseClient? client]) : _client = client;

  bool get isConfigured => _client != null;

  bool get isAuthenticated => _client?.auth.currentSession != null;

  String? get currentUserId => _client?.auth.currentUser?.id;

  Future<({String id, String email})?> getMasterAccount() async {
    final client = _client;
    final account = client?.auth.currentUser;
    final email = account?.email;
    if (client == null || account == null || email == null) return null;
    final allowed = await client
        .rpc<bool>('is_central_administrator')
        .timeout(branchRequestTimeout);
    if (!allowed || currentUserId != account.id) return null;
    return (id: account.id, email: email);
  }

  Future<String?> getCurrentLoginBranchId() async {
    final data = await _client!
        .rpc<Map<String, dynamic>?>('current_login_branch')
        .timeout(branchRequestTimeout);
    return data?['branch_id'] as String?;
  }

  Future<List<BranchLoginChoice>> getBranchLoginChoices() async {
    final client = _client!;
    List<dynamic> rows;
    try {
      rows = await client.rpc<List<dynamic>>('login_branch_choices');
    } on PostgrestException catch (error) {
      if (error.code != '22023' || error.message != 'role "" does not exist') {
        rethrow;
      }
      final accountId = currentUserId;
      final refreshed = await client.auth.refreshSession().timeout(
        branchRequestTimeout,
      );
      if (refreshed.user?.id != accountId || currentUserId != accountId) {
        throw const AuthException('A sessão foi encerrada. Entre novamente.');
      }
      rows = await client.rpc<List<dynamic>>('login_branch_choices');
    }
    return rows
        .map(
          (row) =>
              BranchLoginChoice.fromMap(Map<String, dynamic>.from(row as Map)),
        )
        .toList(growable: false);
  }

  Future<
    ({
      Map<String, dynamic> profile,
      String branchId,
      bool acceptsLegacyDatabase,
    })
  >
  selectLoginBranch(String branchId) async {
    final data = await _client!.rpc<Map<String, dynamic>>(
      'select_login_branch',
      params: {'target_branch': branchId},
    );
    final profile = Map<String, dynamic>.from(data['profile'] as Map);
    if (profile['id'] != currentUserId || data['branch_id'] != branchId) {
      throw const AuthException(
        'A sessão não corresponde à filial selecionada.',
      );
    }
    return (
      profile: profile,
      branchId: branchId,
      acceptsLegacyDatabase: data['accepts_legacy_database'] == true,
    );
  }

  Future<({String company, String branch})?> getBranchLoginCodes(
    String branchId,
  ) async {
    if (!isAuthenticated) return null;
    final row = await _client!
        .from('branches')
        .select('code, companies!inner(code)')
        .eq('id', branchId)
        .maybeSingle();
    final company = row?['companies'];
    final companyCode = company is Map ? company['code'] : null;
    final branchCode = row?['code'];
    if (companyCode is! String || branchCode is! String) return null;
    return (company: companyCode, branch: branchCode);
  }

  Future<
    ({
      Map<String, dynamic> profile,
      String branchId,
      bool acceptsLegacyDatabase,
    })
  >
  signInToBranch({
    required String company,
    required String branch,
    required String email,
    required String password,
  }) async {
    final client = _client!;
    final response = await client.functions.invoke(
      'branch-auth',
      body: {
        'action': 'login',
        'company': company,
        'branch': branch,
        'email': email,
        'password': password,
      },
    );
    final data = Map<String, dynamic>.from(response.data as Map);
    final profile = Map<String, dynamic>.from(data['profile'] as Map);
    final session = await client.auth.setSession(
      data['refresh_token'] as String,
    );
    if (session.user?.id != profile['id']) {
      await signOut();
      throw const AuthException('A sessão não corresponde à conta solicitada.');
    }
    return (
      profile: profile,
      branchId: data['branch_id'] as String,
      acceptsLegacyDatabase: data['accepts_legacy_database'] == true,
    );
  }

  Future<void> requestBranchPasswordReset({
    required String company,
    required String branch,
    required String email,
  }) async {
    await _client!.functions.invoke(
      'branch-auth',
      body: {
        'action': 'recover',
        'company': company,
        'branch': branch,
        'email': email,
      },
    );
  }

  Future<void> completeBranchPasswordReset({
    required String company,
    required String branch,
    required String email,
    required String token,
    required String password,
  }) async {
    await _client!.functions.invoke(
      'branch-auth',
      body: {
        'action': 'complete_recovery',
        'company': company,
        'branch': branch,
        'email': email,
        'token': token,
        'password': password,
      },
    );
  }

  Future<void> signIn(
    String email,
    String password, {
    String? expectedUserId,
  }) async {
    if (!isConfigured) return;
    final response = await _client!.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    if (expectedUserId != null && response.user?.id != expectedUserId) {
      await _client.auth.signOut(scope: SignOutScope.local);
      throw const AuthException(
        'A conta do Supabase tem um ID diferente da conta vinculada aos registros locais.',
        code: 'local_user_mismatch',
      );
    }
  }

  Future<void> signUp(String email, String password, String fullName) async {
    await signUpAndGetUserId(email, password, fullName);
  }

  Future<String?> signUpAndGetUserId(
    String email,
    String password,
    String fullName,
  ) async {
    if (!isConfigured) return null;
    final previousSession = _client!.auth.currentSession;
    final response = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': fullName},
    );
    final refreshToken = previousSession?.refreshToken;
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _client.auth.setSession(
        refreshToken,
        accessToken: previousSession!.accessToken,
      );
    }
    return response.user?.id;
  }

  Future<void> updatePassword(String password) async {
    if (!isConfigured) return;
    await _client!.auth.updateUser(UserAttributes(password: password));
  }

  Future<void> resetPassword(String email) async {
    if (!isConfigured) return;
    await _client!.auth.resetPasswordForEmail(email.trim());
  }

  Future<void> signOut() async {
    if (!isConfigured) return;
    await _client!.auth.signOut();
  }
}
