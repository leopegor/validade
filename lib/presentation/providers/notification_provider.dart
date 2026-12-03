import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/local/notification_local_datasource.dart';
import '../../data/services/notification_scheduler_service.dart';
import 'app_providers.dart';
import 'auth_provider.dart';

final notificationSchedulerProvider = Provider<NotificationSchedulerService>((
  ref,
) {
  final scheduler = NotificationSchedulerService(
    records: ref.watch(expirationRepositoryProvider),
    configs: ref.watch(configRepositoryProvider),
    events: NotificationLocalDataSource(ref.watch(appDatabaseProvider)),
    service: ref.watch(notificationServiceProvider),
    currentUser: () async => ref.read(authStateProvider).value,
  );
  ref
      .read(syncRepositoryProvider)
      .setRemoteChangeCallback(scheduler.rescheduleAll);
  return scheduler;
});

final notificationRescheduleProvider = Provider<NotificationSchedulerService>((
  ref,
) {
  return ref.watch(notificationSchedulerProvider);
});
