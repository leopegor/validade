import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:projeto_validade/domain/entities/sync_status.dart';
import 'package:projeto_validade/domain/entities/user.dart';
import 'package:projeto_validade/domain/entities/user_role.dart';
import 'package:projeto_validade/presentation/providers/auth_provider.dart';
import 'package:projeto_validade/presentation/providers/central_consultation_provider.dart';
import 'package:projeto_validade/presentation/providers/sync_provider.dart';
import 'package:projeto_validade/presentation/routing/route_names.dart';
import 'package:projeto_validade/presentation/widgets/app_scaffold.dart';

class _DrawerAuth extends AuthNotifier {
  _DrawerAuth(this.role);

  final UserRole role;

  @override
  User build() => User(
    id: 'tester',
    email: 'tester@example.test',
    fullName: 'Pessoa de teste',
    role: role,
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
}

Finder _drawerText(String label) =>
    find.descendant(of: find.byType(Drawer), matching: find.text(label));

Future<void> _openDrawer(
  WidgetTester tester, {
  required UserRole role,
  required bool central,
  bool bottomNavigation = true,
}) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => AppScaffold(
          showBottomNav: bottomNavigation,
          child: const Center(child: Text('Painel')),
        ),
      ),
      GoRoute(
        path: RouteNames.adminDashboard,
        builder: (_, _) => const Scaffold(body: Text('Painel da filial')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authStateProvider.overrideWith(() => _DrawerAuth(role)),
        centralConsultationAccessProvider.overrideWith((ref) async => central),
        syncStatusStreamProvider.overrideWith(
          (ref) => Stream.value(SyncStatus.synced),
        ),
        pendingSyncCountProvider.overrideWith((ref) async => 0),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'administração central tem atalhos distintos e sem repetir a navegação inferior',
    (tester) async {
      await _openDrawer(tester, role: UserRole.admin, central: true);

      expect(_drawerText('Consulta central'), findsOneWidget);
      expect(_drawerText('Empresas e filiais'), findsOneWidget);
      expect(_drawerText('Usuários e vínculos'), findsOneWidget);
      expect(_drawerText('Administração da filial'), findsOneWidget);
      for (final label in [
        'Cadastros centrais',
        'Gerenciar Funcionários',
        'Gerenciar Setores',
        'Início',
        'Produtos',
        'Alertas',
        'Escanear',
        'Vencidos',
      ]) {
        expect(_drawerText(label), findsNothing);
      }
      expect(find.byType(NavigationBar), findsOneWidget);
    },
  );

  testWidgets(
    'administrador da filial mantém o acesso ao painel sem atalhos centrais',
    (tester) async {
      await _openDrawer(tester, role: UserRole.admin, central: false);
      expect(_drawerText('Empresas e filiais'), findsNothing);
      expect(_drawerText('Consulta central'), findsNothing);
      await tester.tap(_drawerText('Administração da filial'));
      await tester.pumpAndSettle();
      expect(find.text('Painel da filial'), findsOneWidget);
    },
  );

  testWidgets(
    'menu oferece atalhos operacionais quando a navegação inferior está oculta',
    (tester) async {
      await _openDrawer(
        tester,
        role: UserRole.employee,
        central: false,
        bottomNavigation: false,
      );
      expect(_drawerText('Produtos'), findsOneWidget);
      expect(_drawerText('Administração da filial'), findsNothing);
    },
  );
}
