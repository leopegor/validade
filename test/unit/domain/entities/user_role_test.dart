import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/domain/entities/user_role.dart';

void main() {
  test('converte código de papel com segurança', () {
    expect(UserRole.fromCode(null), UserRole.employee);
    expect(UserRole.fromCode(' ADMIN '), UserRole.admin);
    expect(UserRole.fromCode('employee'), UserRole.employee);
    expect(UserRole.fromCode('bogus'), UserRole.employee);
  });

  test('expõe atalhos isAdmin/isEmployee', () {
    expect(UserRole.admin.isAdmin, isTrue);
    expect(UserRole.admin.isEmployee, isFalse);
    expect(UserRole.employee.isAdmin, isFalse);
    expect(UserRole.employee.isEmployee, isTrue);
  });
}
