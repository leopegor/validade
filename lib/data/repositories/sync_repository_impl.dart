import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:uuid/uuid.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/security/branch_login.dart';
import '../../core/constants/app_constants.dart';
import '../../core/network/network_info.dart';
import '../../domain/entities/sync_status.dart';
import '../../domain/repositories/sync_repository.dart';
import '../datasources/local/app_database.dart';
import '../datasources/local/auth_local_datasource.dart';
import '../datasources/local/config_local_datasource.dart';
import '../datasources/local/expiration_local_datasource.dart';
import '../datasources/local/product_local_datasource.dart';
import '../datasources/local/sector_local_datasource.dart';
import '../datasources/local/sync_queue_local_datasource.dart';
import '../datasources/remote/supabase_sync_datasource.dart';
import '../models/sync_queue_item_model.dart';

class SyncRepositoryImpl implements SyncRepository {
  final SyncQueueLocalDataSource _queueDataSource;
  final SupabaseSyncDataSource _supabaseDataSource;
  final NetworkInfo _networkInfo;
  final ProductLocalDataSource _productLocalDataSource;
  final SectorLocalDataSource _sectorLocalDataSource;
  final ExpirationLocalDataSource _expirationLocalDataSource;
  final ConfigLocalDataSource _configLocalDataSource;
  final AuthLocalDataSource _authLocalDataSource;
  final AppDatabase _appDatabase;
  final SharedPreferences? _prefs;

  final StreamController<SyncStatus> _statusController =
      StreamController<SyncStatus>.broadcast();
  StreamSubscription<bool>? _connectivitySubscription;
  Timer? _periodicTimer;
  Completer<void>? _syncCompletion;
  bool _branchSwitchInProgress = false;

  Future<T> withSyncPaused<T>(Future<T> Function() action) async {
    if (_branchSwitchInProgress) {
      throw StateError('Já existe uma troca de filial em andamento.');
    }
    _branchSwitchInProgress = true;
    try {
      await waitForIdle().timeout(branchRequestTimeout);
      return await action();
    } finally {
      _branchSwitchInProgress = false;
    }
  }

  Future<void> waitForIdle() => _syncCompletion?.future ?? Future<void>.value();
  SyncStatus _currentStatus = SyncStatus.synced;
  String? _lastError;
  Future<void> Function()? _onRemoteChangesApplied;

  SyncRepositoryImpl({
    SyncQueueLocalDataSource? queueDataSource,
    SupabaseSyncDataSource? supabaseDataSource,
    NetworkInfo? networkInfo,
    ProductLocalDataSource? productLocalDataSource,
    SectorLocalDataSource? sectorLocalDataSource,
    ExpirationLocalDataSource? expirationLocalDataSource,
    ConfigLocalDataSource? configLocalDataSource,
    AuthLocalDataSource? authLocalDataSource,
    AppDatabase? appDatabase,
    this._prefs,
  }) : _queueDataSource = queueDataSource ?? SyncQueueLocalDataSource(),
       _supabaseDataSource = supabaseDataSource ?? SupabaseSyncDataSource(),
       _networkInfo = networkInfo ?? NetworkInfoImpl(),
       _productLocalDataSource =
           productLocalDataSource ?? ProductLocalDataSource(),
       _sectorLocalDataSource =
           sectorLocalDataSource ?? SectorLocalDataSource(),
       _expirationLocalDataSource =
           expirationLocalDataSource ?? ExpirationLocalDataSource(),
       _configLocalDataSource =
           configLocalDataSource ?? ConfigLocalDataSource(),
       _authLocalDataSource = authLocalDataSource ?? AuthLocalDataSource(),
       _appDatabase = appDatabase ?? AppDatabase.instance {
    _connectivitySubscription = _networkInfo.onConnectivityChanged.listen((
      hasNet,
    ) {
      if (!hasNet) {
        _updateStatus(SyncStatus.offline);
      } else {
        unawaited(syncNow());
      }
    });
    _periodicTimer = Timer.periodic(
      AppConstants.syncInterval,
      (_) => unawaited(syncNow()),
    );
    unawaited(_publishInitialStatus());
  }

  void setRemoteChangeCallback(Future<void> Function() callback) {
    _onRemoteChangesApplied = callback;
  }

  Future<void> _publishInitialStatus() async {
    if (!await _networkInfo.isConnected) {
      _updateStatus(SyncStatus.offline);
      return;
    }
    final pending = await _queueDataSource.getPendingCount();
    _updateStatus(pending > 0 ? SyncStatus.pending : SyncStatus.synced);
  }

  @override
  Stream<SyncStatus> get syncStatusStream => _statusController.stream;

  @override
  SyncStatus get currentStatus => _currentStatus;

  @override
  String? get lastError => _lastError;

  void _updateStatus(SyncStatus status, {String? error}) {
    _currentStatus = status;
    if (error != null) _lastError = error;
    if (status != SyncStatus.error) _lastError = null;
    if (!_statusController.isClosed) _statusController.add(status);
  }

  @override
  Future<int> getPendingQueueCount() => _queueDataSource.getPendingCount();

  @override
  Future<List<SyncQueueItem>> getPendingQueueItems() =>
      _queueDataSource.getPendingItems();

  @override
  Future<void> enqueueOperation({
    required String entityName,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    final now = DateTime.now().toUtc();
    final item = SyncQueueItemModel(
      id: const Uuid().v4(),
      entityName: entityName,
      entityId: entityId,
      operation: operation,
      payloadJson: '{}',
      status: 'pending',
      createdAt: now,
      updatedAt: now,
    );
    await _queueDataSource.enqueueItem(
      SyncQueueItemModel.fromEntity(
        item.copyWith(payloadJson: jsonEncode(payload)),
      ),
    );
    unawaited(syncNow());
  }

  @override
  Future<void> syncNow({bool retryFailed = false}) async {
    if (_syncCompletion != null || _branchSwitchInProgress) return;
    final completion = _syncCompletion = Completer<void>();
    try {
      if (!await _networkInfo.isConnected) {
        _updateStatus(SyncStatus.offline);
        return;
      }
      if (!_supabaseDataSource.isConfigured) {
        final pending = await _queueDataSource.getPendingCount();
        _updateStatus(pending > 0 ? SyncStatus.pending : SyncStatus.synced);
        return;
      }

      if (!_supabaseDataSource.hasAuthenticatedSession) {
        _updateStatus(
          SyncStatus.error,
          error: 'Reconecte sua conta ao Supabase para sincronizar.',
        );
        return;
      }

      _updateStatus(SyncStatus.syncing);
      if (retryFailed) await _queueDataSource.rescheduleFailedItems();
      await _pushQueue();
      await _pullRemoteChanges();
      await _queueDataSource.clearCompleted();
      final pending = await _queueDataSource.getPendingCount();
      _updateStatus(pending > 0 ? SyncStatus.pending : SyncStatus.synced);
    } catch (e) {
      _updateStatus(SyncStatus.error, error: e.toString());
    } finally {
      _syncCompletion = null;
      completion.complete();
    }
  }

  Future<void> _pushQueue() async {
    final now = DateTime.now().toUtc();
    final items = await _queueDataSource.getSchedulableItems(
      now: now,
      staleBefore: now.subtract(const Duration(minutes: 5)),
    );
    if (items.isEmpty) return;
    final companyId = await _supabaseDataSource.getActiveCompanyId();
    for (final item in items) {
      try {
        await _queueDataSource.updateItemStatus(
          id: item.id,
          status: 'processing',
        );
        await _supabaseDataSource.pushQueueItem(item, companyId: companyId);
        await _queueDataSource.removeItem(item.id);
      } catch (e) {
        final retries = item.retryCount + 1;
        final backoff = Duration(
          minutes: min(1 << min(retries, 6), 60),
          seconds: Random.secure().nextInt(30),
        );
        await _queueDataSource.updateItemStatus(
          id: item.id,
          status: 'failed',
          errorMessage: e.toString(),
          nextAttemptAt: DateTime.now().toUtc().add(backoff),
          incrementRetry: true,
        );
      }
    }
  }

  String _syncCursorKey(SharedPreferences prefs) => branchLoginEnabled
      ? '${AppConstants.prefLastSyncTime}_v2_${prefs.getString(boundBranchPreferenceKey)}'
      : AppConstants.prefLastSyncTime;

  Future<void> _pullRemoteChanges() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    final lastSync = DateTime.tryParse(
      prefs.getString(_syncCursorKey(prefs)) ?? '',
    );

    final users = await _supabaseDataSource.fetchUsersSince(lastSync);
    final sectors = await _supabaseDataSource.fetchSectorsSince(lastSync);
    final products = await _supabaseDataSource.fetchProductsSince(lastSync);
    final records = await _supabaseDataSource.fetchExpirationRecordsSince(
      lastSync,
    );
    final alertConfigs = await _supabaseDataSource.fetchAlertConfigsSince(
      lastSync,
    );
    final notificationSettings = await _supabaseDataSource
        .fetchNotificationSettingsSince(lastSync);
    final appConfigs = await _supabaseDataSource.fetchAppConfigsSince(lastSync);

    final appliedTimes = <DateTime>[];
    final db = await _appDatabase.database;
    await db.transaction((tx) async {
      final pendingKeys = await _queueDataSource.getPendingEntityKeys(
        executor: tx,
      );
      for (final user in users) {
        if (!_canApply('users', user.id, user.updatedAt, pendingKeys)) continue;
        final localUpdated = await _authLocalDataSource.getUpdatedAt(
          user.id,
          executor: tx,
        );
        if (_isOlder(user.updatedAt, localUpdated)) continue;
        await _authLocalDataSource.saveSyncedUser(user, executor: tx);
        appliedTimes.add(user.updatedAt);
      }
      for (final sector in sectors) {
        if (!_canApply('sectors', sector.id, sector.updatedAt, pendingKeys)) {
          continue;
        }
        if (_isOlder(
          sector.updatedAt,
          await _sectorLocalDataSource.getUpdatedAt(sector.id, executor: tx),
        )) {
          continue;
        }
        await _sectorLocalDataSource.saveSector(sector, executor: tx);
        appliedTimes.add(sector.updatedAt);
      }
      for (final product in products) {
        if (!_canApply(
          'products',
          product.id,
          product.updatedAt,
          pendingKeys,
        )) {
          continue;
        }
        if (_isOlder(
          product.updatedAt,
          await _productLocalDataSource.getUpdatedAt(product.id, executor: tx),
        )) {
          continue;
        }
        await _productLocalDataSource.saveProduct(product, executor: tx);
        appliedTimes.add(product.updatedAt);
      }
      for (final record in records) {
        if (!_canApply(
          'expiration_records',
          record.id,
          record.updatedAt,
          pendingKeys,
        )) {
          continue;
        }
        if (_isOlder(
          record.updatedAt,
          await _expirationLocalDataSource.getUpdatedAt(
            record.id,
            executor: tx,
          ),
        )) {
          continue;
        }
        await _expirationLocalDataSource.saveRecord(record, executor: tx);
        appliedTimes.add(record.updatedAt);
      }
      for (final config in alertConfigs) {
        if (!_canApply(
          'alert_configurations',
          config.id,
          config.updatedAt,
          pendingKeys,
        )) {
          continue;
        }
        if (_isOlder(
          config.updatedAt,
          await _configLocalDataSource.getAlertConfigUpdatedAt(
            config.id,
            executor: tx,
          ),
        )) {
          continue;
        }
        await _configLocalDataSource.saveAlertConfiguration(
          config,
          executor: tx,
        );
        appliedTimes.add(config.updatedAt);
      }
      for (final config in appConfigs) {
        final key = config['key'] as String;
        final remoteUpdatedAt = DateTime.parse(config['updated_at'] as String);
        if (!_canApply(
              'app_configurations',
              key,
              remoteUpdatedAt,
              pendingKeys,
            ) ||
            _isOlder(
              remoteUpdatedAt,
              await _configLocalDataSource.getAppConfigUpdatedAt(
                key,
                executor: tx,
              ),
            )) {
          continue;
        }
        await _configLocalDataSource.saveAppConfig(
          key,
          config['value'] as String,
          updatedAt: remoteUpdatedAt,
          executor: tx,
        );
        appliedTimes.add(remoteUpdatedAt);
      }
      for (final settings in notificationSettings) {
        if (!_canApply(
          'notification_settings',
          settings.id,
          settings.updatedAt,
          pendingKeys,
        )) {
          continue;
        }
        if (_isOlder(
          settings.updatedAt,
          await _configLocalDataSource.getNotificationSettingsUpdatedAt(
            settings.id,
            executor: tx,
          ),
        )) {
          continue;
        }
        await _configLocalDataSource.saveNotificationSettings(
          settings,
          executor: tx,
        );
        appliedTimes.add(settings.updatedAt);
      }
    });

    DateTime? serverCursor;
    for (final updated in appliedTimes) {
      final utc = updated.toUtc();
      if (serverCursor == null || utc.isAfter(serverCursor)) serverCursor = utc;
    }
    if (serverCursor != null) {
      await prefs.setString(
        _syncCursorKey(prefs),
        serverCursor.toIso8601String(),
      );
    }
    if (appliedTimes.isNotEmpty) {
      await _onRemoteChangesApplied?.call();
    }
  }

  bool _canApply(
    String entity,
    String id,
    DateTime remoteUpdatedAt,
    Set<String> pendingKeys,
  ) {
    if (pendingKeys.contains('$entity:$id')) return false;
    return true;
  }

  bool _isOlder(DateTime remote, DateTime? local) {
    if (local == null) return false;
    return !remote.toUtc().isAfter(local.toUtc());
  }

  @override
  Future<void> retryItem(String itemId) async {
    await _queueDataSource.updateItemStatus(
      id: itemId,
      status: 'pending',
      errorMessage: null,
      nextAttemptAt: DateTime.now().toUtc(),
      resetRetry: true,
    );
    await syncNow();
  }

  @override
  Future<void> resetCursor() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.remove(_syncCursorKey(prefs));
  }

  @override
  Future<void> clearCompletedQueue() => _queueDataSource.clearCompleted();

  void dispose() {
    _connectivitySubscription?.cancel();
    _periodicTimer?.cancel();
    _statusController.close();
  }
}
