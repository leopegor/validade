import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/failures.dart';
import '../../domain/entities/branch_login_choice.dart';
import '../../domain/entities/user.dart';
import 'app_providers.dart';
import 'dashboard_provider.dart';
import 'expiration_provider.dart';
import 'product_provider.dart';
import 'sector_provider.dart';
import 'sync_provider.dart';

final firstAccessRequiredProvider = FutureProvider<bool>((ref) async {
  return ref.watch(authRepositoryProvider).isFirstAccessRequired();
});

final authStateProvider = AsyncNotifierProvider<AuthNotifier, User?>(
  AuthNotifier.new,
);

class AuthNotifier extends AsyncNotifier<User?> {
  @override
  FutureOr<User?> build() async {
    final repo = ref.watch(authRepositoryProvider);
    return await repo.getCurrentUser();
  }

  Future<User> registerFirstUser({
    required String pin,
    required String email,
    required String fullName,
    required String password,
  }) async {
    final user = await ref
        .read(authRepositoryProvider)
        .registerFirstUser(
          pin: pin,
          email: email,
          fullName: fullName,
          password: password,
        );
    state = AsyncValue.data(user);
    ref.invalidate(firstAccessRequiredProvider);
    return user;
  }

  Future<User> login(
    String email,
    String password, {
    String? company,
    String? branch,
  }) async {
    final user = await ref
        .read(authRepositoryProvider)
        .login(email, password, company: company, branch: branch);
    state = AsyncValue.data(user);
    return user;
  }

  Future<List<BranchLoginChoice>> beginBranchLogin(
    String email,
    String password,
  ) async {
    final repository = ref.read(authRepositoryProvider);
    final sync = ref.read(syncRepositoryProvider);
    await repository.logout();
    await sync.waitForIdle();
    final choices = await repository.beginBranchLogin(email, password);
    if (choices.isEmpty) {
      final master = await repository.getCurrentUser();
      if (master?.isMaster != true) {
        throw const AuthFailure('Não foi possível confirmar a conta master.');
      }
      state = AsyncValue.data(master);
    }
    return choices;
  }

  Future<void> selectLoginBranch(BranchLoginChoice branch) async {
    final user = await ref
        .read(authRepositoryProvider)
        .selectLoginBranch(branch);
    state = AsyncValue.data(user);
    unawaited(ref.read(syncRepositoryProvider).syncNow());
  }

  Future<void> switchBranch(BranchLoginChoice branch) async {
    final repository = ref.read(authRepositoryProvider);
    final sync = ref.read(syncRepositoryProvider);
    try {
      final user = await sync.withSyncPaused(
        () => repository.selectLoginBranch(branch),
      );
      state = AsyncValue.data(user);
      _invalidateBranchViews();
      unawaited(
        sync.syncNow().then((_) {
          if (ref.mounted && identical(state.asData?.value, user)) {
            _invalidateBranchViews();
          }
        }),
      );
    } on TimeoutException {
      throw const AuthFailure(
        'A sincronização da filial atual ainda está em andamento. Tente novamente.',
      );
    } catch (_) {
      await refresh();
      rethrow;
    }
  }

  void _invalidateBranchViews() {
    ref.invalidate(productSearchQueryProvider);
    ref.invalidate(productSectorFilterProvider);
    ref.invalidate(expirationSectorFilterProvider);
    ref.invalidate(productListProvider);
    ref.invalidate(productDetailProvider);
    ref.invalidate(activeExpirationRecordsProvider);
    ref.invalidate(expiredRecordsProvider);
    ref.invalidate(productExpirationRecordsProvider);
    ref.invalidate(sectorsProvider);
    ref.invalidate(allSectorsAdminProvider);
    ref.invalidate(dashboardMetricsProvider);
    ref.invalidate(pendingSyncCountProvider);
  }

  @override
  bool updateShouldNotify(AsyncValue<User?> previous, AsyncValue<User?> next) =>
      previous.asData?.value?.role != next.asData?.value?.role ||
      super.updateShouldNotify(previous, next);

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    state = const AsyncValue.data(null);
  }

  Future<void> resetPassword(String email, {String? company, String? branch}) =>
      ref
          .read(authRepositoryProvider)
          .resetPassword(email, company: company, branch: branch);

  Future<void> changePassword(String current, String next) async {
    try {
      await ref.read(authRepositoryProvider).changePassword(current, next);
    } finally {
      await refresh();
    }
  }

  Future<String?> adminResetPassword(String userId) =>
      ref.read(authRepositoryProvider).adminResetPassword(userId);

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () => ref.read(authRepositoryProvider).getCurrentUser(),
    );
  }
}
