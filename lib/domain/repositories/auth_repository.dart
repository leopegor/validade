import '../entities/branch_login_choice.dart';
import '../entities/user.dart';

abstract class AuthRepository {
  Future<bool> isFirstAccessRequired();
  Future<User> registerFirstUser({
    required String pin,
    required String email,
    required String fullName,
    required String password,
  });
  Future<User?> getCurrentUser();
  Future<User> login(
    String email,
    String password, {
    String? company,
    String? branch,
  });
  Future<List<BranchLoginChoice>> beginBranchLogin(
    String email,
    String password,
  );
  Future<({String? currentBranchId, List<BranchLoginChoice> branches})>
  getBranchSwitchOptions();
  Future<User> selectLoginBranch(BranchLoginChoice branch);
  Future<void> logout();
  Future<void> resetPassword(String email, {String? company, String? branch});
  Future<void> changePassword(String currentPassword, String newPassword);
  Future<String?> adminResetPassword(String userId);
  Future<List<User>> getAllUsers();
  Future<User> createUser({
    required String email,
    required String fullName,
    required String password,
    required String role,
  });
  Future<User> updateUser(User user);
  Future<void> setUserActiveStatus(String userId, bool isActive);
}
