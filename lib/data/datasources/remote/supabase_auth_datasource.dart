import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAuthDataSource {
  final SupabaseClient? _client;

  SupabaseAuthDataSource([SupabaseClient? client]) : _client = client;

  bool get isConfigured => _client != null;

  bool get isAuthenticated => _client?.auth.currentSession != null;

  String? get currentUserId => _client?.auth.currentUser?.id;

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
