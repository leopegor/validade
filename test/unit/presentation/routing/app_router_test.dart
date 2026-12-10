import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:projeto_validade/core/security/branch_login.dart';
import 'package:projeto_validade/domain/entities/user.dart';
import 'package:projeto_validade/domain/entities/user_role.dart';
import 'package:projeto_validade/presentation/providers/central_consultation_provider.dart';
import 'package:projeto_validade/presentation/providers/auth_provider.dart';
import 'package:projeto_validade/presentation/routing/app_router.dart';
import 'package:projeto_validade/presentation/routing/route_names.dart';

class _PendingAuth extends AuthNotifier {
  _PendingAuth(this.session);

  final Future<User?> session;

  @override
  Future<User?> build() => session;
}

void main() {
  testWidgets('aguarda a sessão antes de abrir uma rota protegida', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final session = Completer<User?>();
    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(() => _PendingAuth(session.future)),
        firstAccessRequiredProvider.overrideWith((ref) async => false),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    router.go(RouteNames.adminUsers);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    session.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('Entrar no Sistema'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    if (!passwordRecoveryAvailable) {
      expect(find.text('Esqueceu a senha?'), findsNothing);
      return;
    }
    await tester.tap(find.text('Esqueceu a senha?'));
    await tester.pumpAndSettle();
    expect(find.text('Redefinir Senha'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Entrar no Sistema'), findsOneWidget);
  });

  testWidgets('primeiro acesso abre o cadastro do administrador', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(() => _PendingAuth(Future.value(null))),
        firstAccessRequiredProvider.overrideWith((ref) async => true),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Primeiro acesso'), findsOneWidget);
    await tester.tap(find.text('Primeiro acesso'));
    await tester.pumpAndSettle();

    expect(find.text('Cadastre o primeiro usuário'), findsOneWidget);
    expect(find.text('PIN de primeiro acesso'), findsOneWidget);
  }, skip: branchLoginEnabled);

  testWidgets('master abre o painel central e fica nas rotas centrais', (
    tester,
  ) async {
    final now = DateTime.utc(2026);
    final user = User(
      id: 'master',
      email: 'master@example.com',
      fullName: 'Master',
      role: UserRole.admin,
      isMaster: true,
      createdAt: now,
      updatedAt: now,
    );
    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(() => _PendingAuth(Future.value(user))),
        firstAccessRequiredProvider.overrideWith((ref) async => false),
        centralConsultationAccessProvider.overrideWith((ref) async => false),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Empresas e filiais'), findsOneWidget);
    expect(find.text('Administração central'), findsOneWidget);
    expect(find.text('Consulta central'), findsOneWidget);
    await tester.tap(find.text('Usuários e vínculos'));
    await tester.pumpAndSettle();
    expect(
      find.text('Acesso exclusivo da administração central.'),
      findsOneWidget,
    );

    router.go(RouteNames.productList);
    await tester.pumpAndSettle();
    expect(find.text('Empresas e filiais'), findsOneWidget);
  }, skip: !branchLoginEnabled);
}
