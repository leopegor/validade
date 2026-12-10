import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:projeto_validade/core/security/branch_login.dart';
import 'package:projeto_validade/domain/entities/user_role.dart';
import 'package:projeto_validade/presentation/providers/central_consultation_provider.dart';
import 'package:projeto_validade/presentation/providers/central_provisioning_provider.dart';
import 'package:projeto_validade/presentation/screens/admin/branch_operator_screen.dart';
import 'package:projeto_validade/presentation/screens/admin/central_provisioning_screen.dart';
import 'package:projeto_validade/presentation/screens/admin/user_management_screen.dart';

class _ProvisioningSpy extends CentralProvisioning {
  _ProvisioningSpy() : super(null);

  (String, String, String, String)? company;
  (String, String, UserRole)? user;
  (String, String, String)? branch;

  String? searched;
  (String, String, String, UserRole)? savedAccess;

  @override
  Future<CentralAccountAccess?> findBranchAccess(String email) async {
    searched = email;
    return (
      id: 'conta-existente',
      name: 'Pessoa cadastrada',
      email: email,
      active: true,
      memberships: [
        (
          companyId: 'minuano',
          companyName: 'Minuano',
          branchId: 'tronca',
          branchName: 'Tronca',
          role: UserRole.employee,
        ),
      ],
    );
  }

  @override
  Future<void> saveBranchAccess({
    required String userId,
    required String companyId,
    required String branchId,
    required UserRole role,
  }) async {
    savedAccess = (userId, companyId, branchId, role);
  }

  @override
  Future<void> createBranch({
    required String companyId,
    required String branchName,
    required String branchCode,
  }) async {
    branch = (companyId, branchName, branchCode);
  }

  @override
  Future<void> createCompany({
    required String companyName,
    required String companyCode,
    required String branchName,
    required String branchCode,
  }) async {
    company = (companyName, companyCode, branchName, branchCode);
  }

  @override
  Future<void> createUser({
    required String requestId,
    required String companyId,
    required String branchId,
    required String name,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    user = (companyId, branchId, role);
  }
}

Future<void> _open(
  WidgetTester tester,
  _ProvisioningSpy spy, {
  bool allowed = true,
  bool users = false,
  bool companies = false,
  bool fromAdminPanel = false,
}) async {
  tester.view.physicalSize = const Size(1100, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final router = fromAdminPanel
      ? GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const UserManagementEntryScreen(),
            ),
          ],
        )
      : null;
  if (router != null) addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        centralConsultationAccessProvider.overrideWith((ref) async => allowed),
        centralProvisioningProvider.overrideWithValue(spy),
        branchStaffProvider.overrideWith(
          (ref) async => [
            {
              'id': 'staff',
              'full_name': 'Operador da Tronca',
              'email': 'tronca@example.test',
              'role': 'employee',
              'is_active': true,
            },
          ],
        ),
        allUsersProvider.overrideWith((ref) async => []),
        centralDirectoryProvider.overrideWith(
          (ref) async => (
            companies: [
              {'id': 'minuano', 'name': 'Minuano', 'code': 'minuano'},
              {'id': 'outra', 'name': 'Outra', 'code': 'outra'},
            ],
            branches: [
              {
                'id': 'tronca',
                'company_id': 'minuano',
                'name': 'Tronca',
                'code': 'tronca',
              },
              {
                'id': 'norte',
                'company_id': 'outra',
                'name': 'Norte',
                'code': 'norte',
              },
            ],
          ),
        ),
      ],
      child: router != null
          ? MaterialApp.router(routerConfig: router)
          : MaterialApp(
              home: companies
                  ? const CentralCompaniesScreen()
                  : CentralProvisioningScreen(showUsers: users),
            ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('bloqueia a tela para contas operacionais', (tester) async {
    await _open(tester, _ProvisioningSpy(), allowed: false);
    expect(
      find.text('Acesso exclusivo da administração central.'),
      findsOneWidget,
    );
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('envia empresa e primeira filial em um cadastro', (tester) async {
    final spy = _ProvisioningSpy();
    await _open(tester, spy);
    final fields = find.byType(TextFormField);
    for (final (index, value) in [
      'Mercado',
      'mercado',
      'Centro',
      'centro',
    ].indexed) {
      await tester.enterText(fields.at(index), value);
    }
    await tester.tap(find.text('Cadastrar empresa e filial'));
    await tester.pumpAndSettle();
    expect(spy.company, ('Mercado', 'mercado', 'Centro', 'centro'));
  });

  testWidgets('seleciona apenas filiais da empresa antes de cadastrar', (
    tester,
  ) async {
    final spy = _ProvisioningSpy();
    await _open(tester, spy, users: true);

    await tester.tap(find.text('Empresa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minuano (MINUANO)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filial'));
    await tester.pumpAndSettle();
    expect(find.text('Norte (NORTE)'), findsNothing);
    await tester.tap(find.text('Tronca (TRONCA)').last);
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    for (final (index, value) in [
      'Uma Pessoa',
      'user@example.test',
      'SenhaInicial123',
    ].indexed) {
      await tester.enterText(fields.at(index), value);
    }
    await tester.tap(find.text('Cadastrar usuário'));
    await tester.pumpAndSettle();
    expect(spy.user, ('minuano', 'tronca', UserRole.employee));
  });

  testWidgets(
    'vincula uma conta existente a outra filial com o papel escolhido',
    (tester) async {
      final spy = _ProvisioningSpy();
      await _open(tester, spy);
      await tester.tap(find.text('Vínculos'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'user@example.test');
      await tester.tap(find.text('Buscar usuário'));
      await tester.pumpAndSettle();
      expect(spy.searched, 'user@example.test');
      expect(find.text('Tronca'), findsOneWidget);
      expect(find.text('Senha inicial'), findsNothing);
      await tester.tap(find.text('Empresa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Outra (OUTRA)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Filial'));
      await tester.pumpAndSettle();
      expect(find.text('Tronca (TRONCA)'), findsNothing);
      await tester.tap(find.text('Norte (NORTE)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<UserRole>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Administrador').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar acesso'));
      await tester.pumpAndSettle();
      expect(spy.savedAccess, (
        'conta-existente',
        'outra',
        'norte',
        UserRole.admin,
      ));
    },
  );

  testWidgets('cadastra outra filial pela tela Empresas e filiais', (
    tester,
  ) async {
    final spy = _ProvisioningSpy();
    await _open(tester, spy, companies: true);
    expect(find.text('Empresas e filiais'), findsOneWidget);
    await tester.tap(find.text('Nova filial'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Empresa existente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minuano (MINUANO)').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Centro');
    await tester.enterText(find.byType(TextFormField).at(1), 'centro');
    await tester.tap(find.text('Cadastrar filial'));
    await tester.pumpAndSettle();
    expect(spy.branch, ('minuano', 'Centro', 'centro'));
    expect(spy.company, isNull);
  });

  testWidgets('admin da filial pode cadastrar e gerenciar operadores', (
    tester,
  ) async {
    await _open(
      tester,
      _ProvisioningSpy(),
      fromAdminPanel: true,
      allowed: false,
    );
    expect(find.text('Operadores da filial'), findsOneWidget);
    expect(find.text('Operador da Tronca'), findsOneWidget);
    expect(find.textContaining('tronca@example.test'), findsOneWidget);
    expect(find.text('Cadastrar operador'), findsOneWidget);
    expect(find.text('Dar acesso a uma conta existente'), findsOneWidget);
    expect(find.text('Revogar acesso à filial'), findsOneWidget);
    expect(find.byType(DropdownButton<UserRole>), findsNothing);
    await tester.tap(find.byTooltip('Editar usuário'));
    await tester.pumpAndSettle();
    expect(find.text('Editar Operador da Tronca'), findsOneWidget);
    expect(find.text('Tipo de usuário'), findsOneWidget);
    expect(find.text('Nova senha (opcional)'), findsOneWidget);
  }, skip: !branchLoginEnabled);
}
