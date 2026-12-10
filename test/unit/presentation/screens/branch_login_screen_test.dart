import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/core/security/branch_login.dart';
import 'package:projeto_validade/domain/entities/branch_login_choice.dart';
import 'package:projeto_validade/domain/entities/user.dart';
import 'package:projeto_validade/presentation/providers/auth_provider.dart';
import 'package:projeto_validade/presentation/screens/auth/login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

class _TestAuth extends AuthNotifier {
  _TestAuth(this.choices);

  final List<BranchLoginChoice> choices;
  final selected = <String>[];
  var canceled = false;
  var authenticated = false;

  @override
  FutureOr<User?> build() => null;

  @override
  Future<List<BranchLoginChoice>> beginBranchLogin(
    String email,
    String password,
  ) async {
    expect(email, 'operator@example.test');
    expect(password, 'SenhaDeTeste1');
    authenticated = true;
    return choices;
  }

  @override
  Future<void> selectLoginBranch(BranchLoginChoice branch) async {
    expect(authenticated, isTrue);
    selected.add(branch.id);
  }

  @override
  Future<void> logout() async => canceled = true;
}

Future<void> _enterCredentials(WidgetTester tester, _TestAuth auth) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authStateProvider.overrideWith(() => auth),
        firstAccessRequiredProvider.overrideWith((ref) async => false),
      ],
      child: const MaterialApp(home: LoginScreen()),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.byType(TextFormField), findsNWidgets(2));
  expect(find.text('Escolha onde quer entrar'), findsNothing);
  await tester.enterText(
    find.byType(TextFormField).at(0),
    'operator@example.test',
  );
  await tester.enterText(find.byType(TextFormField).at(1), 'SenhaDeTeste1');
  await tester.ensureVisible(find.text('Entrar no Sistema'));
  await tester.tap(find.text('Entrar no Sistema'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  testWidgets('entra direto quando a conta tem uma filial', (tester) async {
    final auth = _TestAuth([tronca]);
    await _enterCredentials(tester, auth);
    expect(auth.selected, ['tronca']);
    expect(find.text('Escolha onde quer entrar'), findsNothing);
  }, skip: !branchLoginEnabled);

  testWidgets('pede uma escolha depois de autenticar quando há duas filiais', (
    tester,
  ) async {
    final auth = _TestAuth([tronca, centro]);
    await _enterCredentials(tester, auth);
    expect(auth.selected, isEmpty);
    expect(find.text('Escolha onde quer entrar'), findsOneWidget);
    expect(find.text('Tronca'), findsOneWidget);
    await tester.tap(find.text('Centro'));
    await tester.pumpAndSettle();
    expect(auth.selected, ['centro']);
  }, skip: !branchLoginEnabled);

  testWidgets('encerra a sessão pendente ao cancelar a escolha', (
    tester,
  ) async {
    final auth = _TestAuth([tronca, centro]);
    await _enterCredentials(tester, auth);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(auth.canceled, isTrue);
    expect(auth.selected, isEmpty);
  }, skip: !branchLoginEnabled);
}
