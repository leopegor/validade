import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../domain/entities/expiration_record.dart';
import 'app_providers.dart';
import 'notification_provider.dart';
import 'auth_provider.dart';

final expirationSectorFilterProvider = StateProvider<String?>((ref) => null);

final activeExpirationRecordsProvider =
    FutureProvider.autoDispose<List<ExpirationRecord>>((ref) async {
      final repo = ref.watch(expirationRepositoryProvider);
      final sectorId = ref.watch(expirationSectorFilterProvider);
      return await repo.getRecords(sectorId: sectorId, includeClosed: false);
    });

final expiredRecordsProvider =
    FutureProvider.autoDispose<List<ExpirationRecord>>((ref) async {
      final repo = ref.watch(expirationRepositoryProvider);
      final sectorId = ref.watch(expirationSectorFilterProvider);
      return await repo.getExpiredRecords(sectorId: sectorId);
    });

final productExpirationRecordsProvider = FutureProvider.autoDispose
    .family<List<ExpirationRecord>, String>((ref, productId) async {
      final repo = ref.watch(expirationRepositoryProvider);
      return await repo.getRecords(productId: productId, includeClosed: true);
    });

final expirationActionsProvider = Provider<ExpirationActions>((ref) {
  return ExpirationActions(ref);
});

class ExpirationActions {
  final Ref _ref;
  ExpirationActions(this._ref);

  Future<ExpirationRecord> saveRecord(ExpirationRecord record) async {
    final repo = _ref.read(expirationRepositoryProvider);
    final saved = await repo.saveRecord(record);
    _invalidateAll();
    await _rescheduleNotifications();

    return saved;
  }

  Future<List<ExpirationRecord>> saveMultiple(
    List<ExpirationRecord> records,
  ) async {
    final repo = _ref.read(expirationRepositoryProvider);
    final savedList = await repo.saveMultipleRecords(records);
    _invalidateAll();
    await _rescheduleNotifications();

    return savedList;
  }

  Future<ExpirationRecord> updateRecord(ExpirationRecord record) async {
    final repo = _ref.read(expirationRepositoryProvider);
    final updated = await repo.updateRecord(record);
    _invalidateAll();
    await _rescheduleNotifications();
    return updated;
  }

  Future<void> updateQuantity(String recordId, double newQuantity) async {
    final repo = _ref.read(expirationRepositoryProvider);
    await repo.updateRecordQuantity(recordId, newQuantity);
    _invalidateAll();
    await _rescheduleNotifications();
  }

  Future<void> deleteRecord(String recordId) async {
    final repo = _ref.read(expirationRepositoryProvider);
    final authUser = _ref.read(authStateProvider).value;
    if (authUser == null) throw Exception('Usuário não autenticado.');

    await repo.deleteRecord(
      recordId,
      requestedByUserId: authUser.id,
      isAdmin: authUser.isAdmin,
    );
    _invalidateAll();
    await _rescheduleNotifications();
  }

  Future<void> _rescheduleNotifications() async {
    try {
      await _ref.read(notificationRescheduleProvider).rescheduleAll();
    } catch (_) {}
  }

  void _invalidateAll() {
    _ref.invalidate(activeExpirationRecordsProvider);
    _ref.invalidate(expiredRecordsProvider);
    _ref.invalidate(productExpirationRecordsProvider);
  }
}
