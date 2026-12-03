import 'package:uuid/uuid.dart';

import '../../core/errors/failures.dart';
import '../../domain/entities/alert_configuration.dart';
import '../../domain/entities/notification_settings.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/config_repository.dart';
import '../../domain/services/access_guard.dart';
import '../datasources/local/auth_local_datasource.dart';
import '../datasources/local/config_local_datasource.dart';
import '../datasources/local/outbox_writer.dart';
import '../models/alert_config_model.dart';
import '../models/notification_settings_model.dart';

class ConfigRepositoryImpl implements ConfigRepository {
  final ConfigLocalDataSource _localDataSource;
  final OutboxWriter _outboxWriter;
  final Future<User?> Function() _currentUser;

  ConfigRepositoryImpl({
    ConfigLocalDataSource? localDataSource,
    OutboxWriter? outboxWriter,
    Future<User?> Function()? currentUser,
  }) : _localDataSource = localDataSource ?? ConfigLocalDataSource(),
       _outboxWriter = outboxWriter ?? OutboxWriter(),
       _currentUser =
           currentUser ?? (() async => AuthLocalDataSource().getCurrentUser());

  @override
  Future<List<AlertConfiguration>> getAlertConfigurations() =>
      _localDataSource.getAlertConfigurations();

  @override
  Future<AlertConfiguration> saveAlertConfiguration(
    AlertConfiguration config,
  ) async {
    AccessGuard(await _currentUser()).requireAdmin();
    if (config.name.trim().isEmpty || config.daysThreshold < 0) {
      throw const ValidationFailure('Configuração de alerta inválida.');
    }

    final id = config.id.isEmpty ? const Uuid().v4() : config.id;
    final now = DateTime.now().toUtc();
    final model = AlertConfigModel(
      id: id,
      name: config.name.trim(),
      daysThreshold: config.daysThreshold,
      urgencyLevel: config.urgencyLevel,
      colorHex: config.colorHex,
      isActive: config.isActive,
      createdAt: config.createdAt,
      updatedAt: now,
    );

    return _outboxWriter.write(
      entityName: 'alert_configurations',
      entityId: model.id,
      operation: 'INSERT',
      payload: model.toMap(),
      action: (tx) =>
          _localDataSource.saveAlertConfiguration(model, executor: tx),
    );
  }

  @override
  Future<void> deleteAlertConfiguration(String id) async {
    AccessGuard(await _currentUser()).requireAdmin();
    await _outboxWriter.write(
      entityName: 'alert_configurations',
      entityId: id,
      operation: 'DELETE',
      payload: {'id': id},
      action: (tx) =>
          _localDataSource.deleteAlertConfiguration(id, executor: tx),
    );
  }

  @override
  Future<NotificationSettings> getNotificationSettings(String userId) =>
      _localDataSource.getNotificationSettings(userId);

  @override
  Future<void> saveNotificationSettings(NotificationSettings settings) async {
    AccessGuard(await _currentUser()).requireAuthenticated();
    final uuidPattern = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    final model = NotificationSettingsModel.fromEntity(
      settings.copyWith(
        id: uuidPattern.hasMatch(settings.id) ? settings.id : const Uuid().v4(),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    await _outboxWriter.write(
      entityName: 'notification_settings',
      entityId: model.id,
      operation: 'INSERT',
      payload: model.toMap(),
      action: (tx) =>
          _localDataSource.saveNotificationSettings(model, executor: tx),
    );
  }

  @override
  Future<String> getNotificationFrequency() async =>
      (await _localDataSource.getAppConfig('notification_frequency')) ??
      'band_entry';

  @override
  Future<String> getDigestPreferredHour() async =>
      (await _localDataSource.getAppConfig('digest_preferred_hour')) ?? '08:00';

  @override
  Future<void> saveNotificationSchedule(String frequency, String hour) async {
    AccessGuard(await _currentUser()).requireAdmin();
    if (!['band_entry', 'daily', 'digest'].contains(frequency)) {
      throw const ValidationFailure('Frequência de notificação inválida.');
    }
    if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(hour)) {
      throw const ValidationFailure('Informe um horário válido (HH:mm).');
    }
    final settings = {
      'notification_frequency': frequency,
      'digest_preferred_hour': hour,
    };
    final updatedAt = DateTime.now().toUtc().toIso8601String();
    await _outboxWriter.writeMany<String>(
      action: (tx) async {
        for (final entry in settings.entries) {
          await _localDataSource.saveAppConfig(
            entry.key,
            entry.value,
            executor: tx,
          );
        }
        return settings.keys.toList();
      },
      events: [
        for (final entry in settings.entries)
          (
            entityName: 'app_configurations',
            entityId: entry.key,
            operation: 'UPDATE',
            payload: {
              'key': entry.key,
              'value': entry.value,
              'updated_at': updatedAt,
            },
          ),
      ],
    );
  }
}
