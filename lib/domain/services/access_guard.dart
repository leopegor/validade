import '../entities/user.dart';
import '../../core/errors/failures.dart';

class AccessGuard {
  final User? user;

  const AccessGuard(this.user);

  bool get isAuthenticated => user != null && user!.isActive;
  bool get isAdmin => isAuthenticated && user!.isAdmin;

  void requireAuthenticated() {
    if (!isAuthenticated) {
      throw const AuthFailure('Sua sessão expirou. Entre novamente.');
    }
  }

  void requireAdmin() {
    requireAuthenticated();
    if (!isAdmin) {
      throw const PermissionFailure(
        'Apenas administradores podem realizar esta ação.',
      );
    }
  }

  void requireOwnerOrAdmin(String ownerId) {
    requireAuthenticated();
    if (!isAdmin && user!.id != ownerId) {
      throw const PermissionFailure(
        'Você só pode alterar registros criados por você.',
      );
    }
  }
}
