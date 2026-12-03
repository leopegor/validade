import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/expiration_record.dart';
import '../../domain/entities/expiration_urgency.dart';
import '../../domain/services/expiration_calculator_service.dart';
import 'app_providers.dart';
import 'expiration_provider.dart';

class DashboardMetrics {
  final int totalMonitoredProducts;
  final int totalActiveRecords;
  final int nearExpiryCount;
  final int expiredCount;
  final int pendingSyncCount;
  final List<ExpirationRecord> urgentRecords;

  const DashboardMetrics({
    required this.totalMonitoredProducts,
    required this.totalActiveRecords,
    required this.nearExpiryCount,
    required this.expiredCount,
    required this.pendingSyncCount,
    required this.urgentRecords,
  });
}

final dashboardMetricsProvider = FutureProvider.autoDispose<DashboardMetrics>((
  ref,
) async {
  final records = await ref.watch(activeExpirationRecordsProvider.future);
  final syncRepo = ref.watch(syncRepositoryProvider);
  final pendingCount = await syncRepo.getPendingQueueCount();

  final distinctProductIds = records.map((r) => r.productId).toSet().length;
  final expiredList = records
      .where((r) => r.urgency == ExpirationUrgency.expired)
      .toList();
  final nearList = records
      .where(
        (r) =>
            r.urgency == ExpirationUrgency.critical ||
            r.urgency == ExpirationUrgency.warning ||
            r.urgency == ExpirationUrgency.near,
      )
      .toList();

  final sortedUrgent = ExpirationCalculatorService.sortForUrgency([
    ...expiredList,
    ...nearList,
  ]);

  return DashboardMetrics(
    totalMonitoredProducts: distinctProductIds,
    totalActiveRecords: records.length,
    nearExpiryCount: nearList.length,
    expiredCount: expiredList.length,
    pendingSyncCount: pendingCount,
    urgentRecords: sortedUrgent.take(15).toList(),
  );
});
