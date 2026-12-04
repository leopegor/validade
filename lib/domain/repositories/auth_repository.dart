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
  Future<User> login(String email, String password);
  Future<void> logout();
  Future<void> resetPassword(String email);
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
