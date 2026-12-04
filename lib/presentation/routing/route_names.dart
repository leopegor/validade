class RouteNames {
  RouteNames._();

  static const String startup = '/startup';
  static const String firstAccess = '/first-access';
  static const String login = '/login';
  static const String resetPassword = '/reset-password';
  static const String dashboard = '/';
  static const String scanner = '/scanner';
  static const String productList = '/products';
  static const String productDetail = '/products/:id';
  static const String productForm = '/product-form';
  static const String batchExpirationRegister = '/expiration-register';
  static const String alertRecords = '/alerts';
  static const String expiredProducts = '/expired';
  static const String profile = '/profile';

  // Rotas Administrativas
  static const String adminDashboard = '/admin';
  static const String adminUsers = '/admin/users';
  static const String adminSectors = '/admin/sectors';
  static const String adminAlertRules = '/admin/alert-rules';
  static const String adminSync = '/admin/sync';
}
