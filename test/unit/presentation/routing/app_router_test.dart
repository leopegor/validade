import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/domain/entities/user.dart';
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
  });
}
