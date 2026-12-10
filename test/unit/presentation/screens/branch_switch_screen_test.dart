import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:projeto_validade/core/security/branch_login.dart';
import 'package:projeto_validade/domain/entities/branch_login_choice.dart';
import 'package:projeto_validade/domain/entities/user.dart';
import 'package:projeto_validade/domain/entities/user_role.dart';
import 'package:projeto_validade/domain/repositories/auth_repository.dart';
import 'package:projeto_validade/presentation/providers/app_providers.dart';
import 'package:projeto_validade/presentation/providers/auth_provider.dart';
import 'package:projeto_validade/presentation/providers/branch_switch_provider.dart';
import 'package:projeto_validade/presentation/screens/auth/branch_switch_screen.dart';

const tronca = BranchLoginChoice(
  id: 'tronca',
  companyName: 'Sacolão Minuano',
  companyCode: 'minuano',
  branchName: 'Tronca',
  branchCode: 'tronca',
);
const centro = BranchLoginChoice(
  id: 'centro',
  companyName: 'Sacolão Minuano',
  companyCode: 'minuano',
  branchName: 'Centro',
  branchCode: 'centro',
);

class SwitchingAuth extends AuthNotifier {
  final completed = Completer<void>();
  BranchLoginChoice? selected;

  @override
  FutureOr<User?> build() => null;

  @override
  Future<void> switchBranch(BranchLoginChoice branch) {
    selected = branch;
    return completed.future;
  }
}

class _LoggedInAuth extends AuthNotifier {
  @override
  FutureOr<User?> build() => User(
    id: 'test-user',
    email: 'user@example.test',
    fullName: 'Usuário',
    role: UserRole.employee,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
}

class _SlowBranches implements AuthRepository {
  var attempts = 0;

  @override
  Future<({String? currentBranchId, List<BranchLoginChoice> branches})>
  getBranchSwitchOptions() {
    if (++attempts == 1) {
      return Completer<
            ({String? currentBranchId, List<BranchLoginChoice> branches})
          >()
          .future;
    }
    return Future.value((currentBranchId: 'tronca', branches: [tronca]));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('marca a filial atual e troca para outra sem pedir senha', (
    tester,
  ) async {
    final auth = SwitchingAuth();
    final router = GoRouter(
      initialLocation: '/switch-branch',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('Painel da filial')),
        GoRoute(
          path: '/switch-branch',
          builder: (_, _) => const BranchSwitchScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(() => auth),
          branchSwitchOptionsProvider.overrideWith(
            (ref) async =>
                (currentBranchId: 'tronca', branches: [tronca, centro]),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Filial atual'), findsOneWidget);
    final current = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'Tronca'),
    );
    expect(current.onTap, isNull);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Centro'));
    await tester.pump();
    expect(auth.selected?.id, 'centro');
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    auth.completed.complete();
    await tester.pumpAndSettle();
    expect(find.text('Painel da filial'), findsOneWidget);
  });

  testWidgets('informa quando a conta só tem a filial atual', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          branchSwitchOptionsProvider.overrideWith(
            (ref) async => (currentBranchId: 'tronca', branches: [tronca]),
          ),
        ],
        child: const MaterialApp(home: BranchSwitchScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Você tem acesso somente à filial atual.'),
      findsOneWidget,
    );
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, 'Tronca')).onTap,
      isNull,
    );
  });

  testWidgets('encerra o carregamento sem resposta e permite tentar de novo', (
    tester,
  ) async {
    final repository = _SlowBranches();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
          authStateProvider.overrideWith(_LoggedInAuth.new),
        ],
        child: const MaterialApp(home: BranchSwitchScreen()),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(branchRequestTimeout);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Tentar novamente'), findsOneWidget);
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Tronca'), findsOneWidget);
    expect(repository.attempts, 2);
  });
}
