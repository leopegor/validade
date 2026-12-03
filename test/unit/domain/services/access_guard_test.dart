import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/core/errors/failures.dart';
import 'package:projeto_validade/domain/entities/user.dart';
import 'package:projeto_validade/domain/entities/user_role.dart';
import 'package:projeto_validade/domain/services/access_guard.dart';

void main() {
  final now = DateTime(2026, 11, 19);

  User user({
    String id = 'usr-1',
    UserRole role = UserRole.employee,
    bool isActive = true,
  }) {
    return User(
      id: id,
      email: '$id@teste.com',
      fullName: 'Usuário Teste',
      role: role,
      isActive: isActive,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('nega acesso a usuário ausente ou inativo', () {
    expect(
      () => const AccessGuard(null).requireAuthenticated(),
      throwsA(isA<AuthFailure>()),
    );
    expect(
      () => AccessGuard(user(isActive: false)).requireAuthenticated(),
      throwsA(isA<AuthFailure>()),
    );
  });

  test('administrador tem acesso a qualquer recurso', () {
    final guard = AccessGuard(user(role: UserRole.admin));
    expect(guard.isAdmin, isTrue);
    expect(() => guard.requireAdmin(), returnsNormally);
    expect(() => guard.requireOwnerOrAdmin('outro-usuario'), returnsNormally);
  });

  test('funcionário só acessa recursos próprios', () {
    final guard = AccessGuard(user());
    expect(guard.isAdmin, isFalse);
    expect(() => guard.requireOwnerOrAdmin('usr-1'), returnsNormally);
    expect(
      () => guard.requireOwnerOrAdmin('outro-usuario'),
      throwsA(isA<PermissionFailure>()),
    );
    expect(() => guard.requireAdmin(), throwsA(isA<PermissionFailure>()));
  });
}
