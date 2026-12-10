import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/failures.dart';
import '../../core/security/branch_login.dart';
import 'auth_provider.dart';

import '../../domain/entities/sync_status.dart';
import 'app_providers.dart';

final syncStatusStreamProvider = StreamProvider<SyncStatus>((ref) {
  final syncRepo = ref.watch(syncRepositoryProvider);
  return syncRepo.syncStatusStream;
});

final pendingSyncCountProvider = FutureProvider.autoDispose<int>((ref) async {
  final syncRepo = ref.watch(syncRepositoryProvider);
  return await syncRepo.getPendingQueueCount();
});

final syncActionsProvider = Provider<SyncActions>((ref) {
  return SyncActions(ref);
});

class SyncActions {
  final Ref _ref;
  SyncActions(this._ref);

  Future<void> syncNow() async {
    final syncRepo = _ref.read(syncRepositoryProvider);
    await syncRepo.syncNow(retryFailed: true);
    _ref.invalidate(pendingSyncCountProvider);
  }

  Future<void> reconnect(String password) async {
    final user = _ref.read(authStateProvider).value;
    final remoteAuth = _ref.read(supabaseAuthDataSourceProvider);
    if (user == null || !remoteAuth.isConfigured) {
      throw const AuthFailure('A conexão com o Supabase está indisponível.');
    }

    try {
      final boundBranch = branchLoginEnabled
          ? await _ref.read(authLocalDataSourceProvider).getBoundBranchId()
          : null;
      await remoteAuth.signIn(user.email, password, expectedUserId: user.id);
      if (branchLoginEnabled) {
        try {
          if (boundBranch == null) {
            throw const AuthFailure(
              'Entre novamente para escolher sua filial.',
            );
          }
          await remoteAuth.selectLoginBranch(boundBranch);
        } catch (_) {
          await remoteAuth.signOut();
          throw const AuthFailure(
            'Não foi possível reconectar à filial atual.',
          );
        }
      }
    } on AuthException catch (error) {
      throw AuthFailure(switch (error.code) {
        'invalid_credentials' =>
          'O e-mail ou a senha foram recusados pelo Supabase.',
        'email_not_confirmed' =>
          'Confirme o e-mail da conta no Supabase antes de sincronizar.',
        'local_user_mismatch' => error.message,
        _ => 'Não foi possível autenticar no Supabase. Tente novamente com internet.',
      });
    }
  }

  Future<void> retryItem(String itemId) async {
    await _ref.read(syncRepositoryProvider).retryItem(itemId);
    _ref.invalidate(pendingSyncCountProvider);
  }

  Future<void> resetCursor() async {
    await _ref.read(syncRepositoryProvider).resetCursor();
  }
}
