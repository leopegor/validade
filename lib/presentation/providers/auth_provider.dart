import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/user.dart';
import 'app_providers.dart';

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

  Future<User> login(String email, String password) async {
    final user = await ref.read(authRepositoryProvider).login(email, password);
    state = AsyncValue.data(user);
    return user;
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    state = const AsyncValue.data(null);
  }

  Future<void> resetPassword(String email) =>
      ref.read(authRepositoryProvider).resetPassword(email);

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
