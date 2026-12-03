enum UserRole {
  admin('admin', 'Administrador'),
  employee('employee', 'Funcionário');

  final String code;
  final String label;

  const UserRole(this.code, this.label);

  static UserRole fromCode(String? code) {
    if (code == null) return UserRole.employee;
    return UserRole.values.firstWhere(
      (r) => r.code == code.toLowerCase().trim(),
      orElse: () => UserRole.employee,
    );
  }

  bool get isAdmin => this == UserRole.admin;
  bool get isEmployee => this == UserRole.employee;
}
