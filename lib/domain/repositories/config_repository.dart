import '../entities/alert_configuration.dart';
import '../entities/notification_settings.dart';

abstract class ConfigRepository {
  Future<List<AlertConfiguration>> getAlertConfigurations();
  Future<AlertConfiguration> saveAlertConfiguration(AlertConfiguration config);
  Future<void> deleteAlertConfiguration(String id);
  Future<NotificationSettings> getNotificationSettings(String userId);
  Future<void> saveNotificationSettings(NotificationSettings settings);
  Future<String> getNotificationFrequency();
  Future<void> saveNotificationSchedule(String frequency, String hour);
  Future<String> getDigestPreferredHour();
}
