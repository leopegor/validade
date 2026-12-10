import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/failures.dart';
import '../../core/security/branch_login.dart';
import '../../domain/entities/branch_login_choice.dart';
import 'app_providers.dart';
import 'auth_provider.dart';

final branchSwitchOptionsProvider =
    FutureProvider.autoDispose<
      ({String? currentBranchId, List<BranchLoginChoice> branches})
    >((ref) async {
      final user = ref.watch(authStateProvider).asData?.value;
      if (user?.isActive != true) {
        return (currentBranchId: null, branches: const <BranchLoginChoice>[]);
      }
      try {
        return await ref
            .watch(authRepositoryProvider)
            .getBranchSwitchOptions()
            .timeout(branchRequestTimeout);
      } on TimeoutException {
        throw const ServerFailure(
          'O Supabase demorou para responder. Tente carregar suas filiais novamente.',
        );
      }
    }, retry: (_, _) => null);
