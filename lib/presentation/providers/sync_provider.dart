import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/sync_status.dart';
import 'app_providers.dart';

final syncStatusStreamProvider = StreamProvider<SyncStatus>((ref) {
  final syncRepo = ref.watch(syncRepositoryProvider);
  return syncRepo.syncStatusStream;
});

final pendingSyncCountProvider = FutureProvider.autoDispose<int>((ref) async {
  final syncRepo = ref.watch(syncRepositoryProvider);
  return await syncRepo.getPendingQueueCount();
});

final syncActionsProvider = Provider<SyncActions>((ref) {
  return SyncActions(ref);
});

class SyncActions {
  final Ref _ref;
  SyncActions(this._ref);

  Future<void> syncNow() async {
    final syncRepo = _ref.read(syncRepositoryProvider);
    await syncRepo.syncNow();
    _ref.invalidate(pendingSyncCountProvider);
  }

  Future<void> retryItem(String itemId) async {
    await _ref.read(syncRepositoryProvider).retryItem(itemId);
    _ref.invalidate(pendingSyncCountProvider);
  }

  Future<void> resetCursor() async {
    await _ref.read(syncRepositoryProvider).resetCursor();
  }
}
