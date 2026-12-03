class AppConstants {
  AppConstants._();

  static const String appName = 'Validade Supermercado';
  static const String appVersion = '1.0.0';

  // Chaves de armazenamento local / preferências
  static const String prefCurrentUserId = 'pref_current_user_id';
  static const String prefSessionToken = 'pref_session_token';
  static const String prefSessionExpiresAt = 'pref_session_expires_at';
  static const String prefLastSyncTime = 'pref_last_sync_time';
  static const String prefOfflineMode = 'pref_offline_mode';

  // Timeouts
  static const Duration apiTimeout = Duration(seconds: 10);
  static const Duration syncInterval = Duration(minutes: 5);
  static const int maxSyncRetries = 5;

  // Open Food Facts API (fallback internacional)
  static const String openFoodFactsEndpoint =
      'https://world.openfoodfacts.org/api/v2/product/';

  // OSCBR API GTIN (base nacional brasileira)
  static const String oscbrEndpoint = 'https://gtin.rscsistemas.com.br';
  static const String oscbrUsername = String.fromEnvironment('OSCBR_USERNAME');
  static const String oscbrPassword = String.fromEnvironment('OSCBR_PASSWORD');
  static const String oscbrToken = String.fromEnvironment('OSCBR_TOKEN');
}
