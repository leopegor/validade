import '../../core/utils/date_formatter.dart';
import '../../domain/entities/alert_configuration.dart';
import '../../domain/entities/expiration_record.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/config_repository.dart';
import '../../domain/repositories/expiration_repository.dart';
import '../datasources/local/notification_local_datasource.dart';
import '../../domain/services/notification_service.dart';

class NotificationSchedulerService {
  static const int _daysToSchedule = 7;

  final ExpirationRepository records;
  final ConfigRepository configs;
  final NotificationLocalDataSource events;
  final NotificationService service;
  final Future<User?> Function() currentUser;

  NotificationSchedulerService({
    required this.records,
    required this.configs,
    required this.events,
    required this.service,
    required this.currentUser,
  });

  Future<void> rescheduleAll() async {
    final user = await currentUser();
    if (user == null || !user.isActive) {
      await service.cancelAll();
      return;
    }

    final settings = await configs.getNotificationSettings(user.id);
    await service.cancelAll();
    if (!settings.pushEnabled) return;

    final frequency = await configs.getNotificationFrequency();
    final hour = frequency == 'digest'
        ? await configs.getDigestPreferredHour()
        : settings.preferredHour;

    final alertConfigs = await configs.getAlertConfigurations();
    final activeConfigs = alertConfigs.where((c) => c.isActive).toList()
      ..sort((a, b) => a.daysThreshold.compareTo(b.daysThreshold));
    final allRecords = await records.getRecords(includeClosed: true);
    final activeRecords = allRecords
        .where((r) => r.status == 'active' && r.quantity > 0)
        .toList();

    if (frequency == 'digest') {
      await _scheduleDigest(user, activeRecords, hour);
      return;
    }
    if (frequency == 'daily') {
      for (final record in activeRecords) {
        await _scheduleDaily(user, record, hour);
      }
      return;
    }
    for (final record in activeRecords) {
      await _scheduleBandEntry(user, record, activeConfigs, hour);
    }
  }

  Future<void> _scheduleBandEntry(
    User user,
    ExpirationRecord record,
    List<AlertConfiguration> configs,
    String hour,
  ) async {
    final days =
        record.daysRemaining ?? DateFormatter.daysUntil(record.expirationDate);
    final product = record.product?.name ?? 'Produto';
    final setor = record.sector?.name ?? 'Setor';

    for (final config in configs) {
      final targetDay = DateTime(
        record.expirationDate.year,
        record.expirationDate.month,
        record.expirationDate.day,
      ).subtract(Duration(days: config.daysThreshold));
      final target = _atHour(targetDay, hour);
      if (!target.isAfter(DateTime.now())) continue;
      await service.schedule(
        id: NotificationService.stableId(
          '${user.id}|${record.id}|band|${config.id}',
        ),
        scheduledDate: target,
        title: 'Alerta: ${config.name}',
        body:
            '$product ($setor) entra na faixa de ${config.daysThreshold} dia(s).',
        payload: record.id,
      );
    }

    final expiredAt = _atHour(
      DateTime(
        record.expirationDate.year,
        record.expirationDate.month,
        record.expirationDate.day + 1,
      ),
      hour,
    );
    if (expiredAt.isAfter(DateTime.now())) {
      await service.schedule(
        id: NotificationService.stableId(
          '${user.id}|${record.id}|band|expired',
        ),
        scheduledDate: expiredAt,
        title: 'Produto vencido',
        body: '$product ($setor) venceu ontem.',
        payload: record.id,
      );
    }

    final current = configs.where((c) => days <= c.daysThreshold).firstOrNull;
    if (days > 0 && current == null) return;
    final bandKey = days < 0 ? 'expired' : current?.id ?? 'critical';
    final bandName = days < 0
        ? 'Vencido'
        : current?.name ?? 'Vencimento iminente';
    final inserted = await events.recordEventOnce(
      userId: user.id,
      recordId: record.id,
      bandKey: bandKey,
      eventKey: 'band_entry',
    );
    if (inserted) {
      await service.showNow(
        id: NotificationService.stableId(
          '${user.id}|${record.id}|$bandKey|now',
        ),
        title: bandName,
        body: '$product ($setor) possui ${record.quantity} unidade(s).',
        payload: record.id,
      );
    }
  }

  Future<void> _scheduleDaily(
    User user,
    ExpirationRecord record,
    String hour,
  ) async {
    final now = DateTime.now();
    for (var i = 0; i < _daysToSchedule; i++) {
      final day = DateTime(now.year, now.month, now.day + i);
      final at = _atHour(day, hour);
      if (!at.isAfter(now)) continue;
      if (at.isAfter(record.expirationDate.add(const Duration(days: 1)))) {
        continue;
      }
      final dateKey = DateFormatter.toDbString(at);
      await service.schedule(
        id: NotificationService.stableId(
          '${user.id}|${record.id}|daily|$dateKey',
        ),
        scheduledDate: at,
        title: 'Validade: ${record.product?.name ?? 'Produto'}',
        body:
            'Vence em ${DateFormatter.format(record.expirationDate)} • ${record.quantity} unidade(s).',
        payload: record.id,
      );
    }
  }

  Future<void> _scheduleDigest(
    User user,
    List<ExpirationRecord> records,
    String hour,
  ) async {
    if (records.isEmpty) return;
    final now = DateTime.now();
    for (var i = 0; i < _daysToSchedule; i++) {
      final day = DateTime(now.year, now.month, now.day + i);
      final at = _atHour(day, hour);
      if (!at.isAfter(now)) continue;
      final urgent =
          records
              .where((r) => DateFormatter.daysUntil(r.expirationDate, day) <= 3)
              .toList()
            ..sort((a, b) => a.expirationDate.compareTo(b.expirationDate));
      final summary = urgent.isEmpty
          ? 'Nenhum lote crítico neste dia.'
          : urgent.take(3).map((r) => r.product?.name ?? 'Produto').join(', ');
      final dateKey = DateFormatter.toDbString(at);
      await service.schedule(
        id: NotificationService.stableId('${user.id}|digest|$dateKey'),
        scheduledDate: at,
        title: 'Resumo de validades',
        body: '${urgent.length} lote(s) em alerta: $summary',
        payload: 'digest',
      );
    }
  }

  DateTime _atHour(DateTime day, String hour) {
    final parts = hour.split(':');
    final h = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 8 : 8;
    final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return DateTime(day.year, day.month, day.day, h, m);
  }
}
